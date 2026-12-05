// ===============================
//  file: lib/voice/answer_matcher.dart
// ===============================
//
// Local (offline) judge for spoken answers. Pure Dart, no Flutter imports, so
// it is easy to unit-test. The result is one of three verdicts:
//   * correct   – clear match, no need to ask the AI,
//   * wrong     – clearly unrelated / wrong number / opposite yes-no,
//   * uncertain – the middle band, sent to the AI judge (if available).
//
// [MatchResult.score] (0..1) is also used as a fallback lean when the AI is
// unavailable: score >= [AnswerMatcher.fallbackLean] counts as correct.

import 'dart:math';

enum LocalVerdict { correct, wrong, uncertain }

class MatchResult {
  final LocalVerdict verdict;
  final double score;
  final String reason; // short debug explanation (not shown to players)

  const MatchResult(this.verdict, this.score, this.reason);

  /// Verdict to use when the AI cannot be asked.
  bool get fallbackCorrect => verdict == LocalVerdict.correct ||
      (verdict == LocalVerdict.uncertain && score >= AnswerMatcher.fallbackLean);

  @override
  String toString() => 'MatchResult($verdict, ${score.toStringAsFixed(2)}, $reason)';
}

class AnswerMatcher {
  /// score >= this → correct without asking the AI.
  static const double correctThreshold = 0.82;

  /// score < this → wrong without asking the AI.
  static const double wrongThreshold = 0.45;

  /// Lean used for uncertain answers when the AI is not reachable.
  static const double fallbackLean = 0.65;

  // ───────────────────────────── public API ─────────────────────────────
  static MatchResult judge(String correctAnswer, String heard) {
    final heardTokens = tokens(heard);
    if (tokens(correctAnswer).isEmpty) {
      // nothing comparable in the stored answer (e.g. "!") – let the AI decide
      return MatchResult(heardTokens.isEmpty ? LocalVerdict.wrong : LocalVerdict.uncertain,
          0.5, 'odpowiedź wzorcowa bez słów');
    }
    if (heardTokens.isEmpty) {
      return const MatchResult(LocalVerdict.wrong, 0, 'brak odpowiedzi');
    }

    // ── yes / no questions ──
    final yn = _yesNo(tokens(_stripParens(correctAnswer)));
    if (yn != null) {
      final said = _yesNo(heardTokens, anywhere: true);
      if (said == null) {
        return const MatchResult(LocalVerdict.uncertain, 0.5, 'tak/nie: brak tak/nie w odpowiedzi');
      }
      return said == yn
          ? const MatchResult(LocalVerdict.correct, 1, 'tak/nie zgodne')
          : const MatchResult(LocalVerdict.wrong, 0, 'tak/nie przeciwne');
    }

    MatchResult? best;
    for (final alt in _alternatives(correctAnswer)) {
      final r = _judgeOne(alt.tokens, heardTokens, person: alt.person);
      if (best == null || _rank(r) > _rank(best)) best = r;
      if (best.verdict == LocalVerdict.correct && best.score >= 1) break;
    }
    return best ?? const MatchResult(LocalVerdict.uncertain, 0.5, 'brak wariantów');
  }

  // A "correct" verdict always wins, then higher score.
  static double _rank(MatchResult r) =>
      (r.verdict == LocalVerdict.correct ? 10 : 0) +
      (r.verdict == LocalVerdict.uncertain ? 1 : 0) +
      r.score;

  // ─────────────────────────── alternatives ────────────────────────────
  /// All acceptable token lists derived from the stored answer.
  static List<List<String>> alternatives(String answer) =>
      _alternatives(answer).map((a) => a.tokens).toList();

  static List<_Alt> _alternatives(String answer) {
    final out = <String>[];
    final main = _stripParens(answer).trim();

    // parenthesised parts: "XIX (19)", "Autochton (lub tubylec)"
    final parens = RegExp(r'[(\[]([^)\]]*)[)\]]').allMatches(answer)
        .map((m) => m.group(1)!.trim())
        .where((s) => s.isNotEmpty);

    void addSplit(String s) {
      // split on "lub", "albo", "czyli", ";", and "/" between non-digits
      final parts = s.split(RegExp(r'\s+(?:lub|albo|czyli|inaczej|ewentualnie)\s+|;|(?<=\D)\s*/\s*(?=\D)',
          caseSensitive: false));
      if (parts.length > 1) out.add(s);
      out.addAll(parts.map((p) => p.trim()).where((p) => p.isNotEmpty));
    }

    if (main.isNotEmpty) addSplit(main);
    for (final p in parens) {
      final low = p.toLowerCase();
      final m = RegExp(r'^(lub|albo|także|takze|inaczej|czyli|ang\.?|łac\.?|lac\.?|obecnie|tzw\.?|potocznie|ew\.?)\s+(.*)$')
          .firstMatch(low);
      if (m != null) {
        addSplit(p.substring(p.length - m.group(2)!.length));
      } else if (p.split(RegExp(r'\s+')).length <= 3) {
        addSplit(p);
      }
    }
    if (out.isEmpty) out.add(answer);

    final result = <_Alt>[];
    final seen = <String>{};
    for (final s in out) {
      final person = _isPersonLike(s);
      for (final variant in [tokens(s), tokens(s, romans: true)]) {
        final key = variant.join(' ');
        if (variant.isNotEmpty && seen.add(key)) result.add(_Alt(variant, person));
      }
    }
    return result;
  }

  static String _stripParens(String s) =>
      s.replaceAll(RegExp(r'[(\[][^)\]]*[)\]]'), ' ');

  // ───────────────────────── single alternative ─────────────────────────
  static MatchResult _judgeOne(List<String> ans, List<String> heard, {bool person = false}) {
    if (ans.isEmpty) return const MatchResult(LocalVerdict.uncertain, 0.5, 'pusta odpowiedź');

    bool isNum(String t) => RegExp(r'^\d+$').hasMatch(t);
    final ansNums = ans.where(isNum).toSet();
    final heardNums = heard.where(isNum).toSet();
    final ansWords = ans.where((t) => !isNum(t)).toList();
    final heardWords = heard.where((t) => !isNum(t)).toList();

    // ── numbers decide hard ──
    if (ansNums.isNotEmpty && heardNums.isNotEmpty) {
      if (!heardNums.containsAll(ansNums)) {
        return MatchResult(LocalVerdict.wrong, 0.1, 'liczba się nie zgadza');
      }
      if (ansWords.isEmpty) {
        return const MatchResult(LocalVerdict.correct, 1, 'liczba zgodna');
      }
      final cov = _coverage(ansWords, heardWords);
      if (cov >= 0.5 || heardWords.isEmpty) {
        return MatchResult(LocalVerdict.correct, max(0.9, cov), 'liczba zgodna + słowa');
      }
      return MatchResult(LocalVerdict.uncertain, 0.7, 'liczba zgodna, słowa nie');
    }
    if (ansNums.isNotEmpty && ansWords.isEmpty && heardNums.isEmpty) {
      // answer is a pure number but no number heard
      return const MatchResult(LocalVerdict.wrong, 0.2, 'oczekiwano liczby');
    }

    final cov = _coverage(ans, heard);
    final whole = _sim(ans.join(), heard.join());
    var score = max(cov, whole);

    // surname-only for people: "Adam Mickiewicz" ← "Mickiewicza"
    if (score < correctThreshold && person && ans.length >= 2 && ans.length <= 3 && heard.length <= 2) {
      final last = ans.last;
      final s = heard.map((h) => _tokenSim(last, h)).fold<double>(0, max);
      if (s >= 0.85) score = max(score, 0.9);
    }

    if (score >= correctThreshold) {
      return MatchResult(LocalVerdict.correct, score, 'zgodność ${score.toStringAsFixed(2)}');
    }
    if (score < wrongThreshold) {
      return MatchResult(LocalVerdict.wrong, score, 'brak zgodności ${score.toStringAsFixed(2)}');
    }
    return MatchResult(LocalVerdict.uncertain, score, 'niepewne ${score.toStringAsFixed(2)}');
  }

  /// Person heuristic: 2–3 words, every one capitalised, no digits
  /// ("Adam Mickiewicz", "Hansa Klossa").
  static bool _isPersonLike(String s) {
    final words = s.trim().split(RegExp(r'\s+'));
    return words.length >= 2 && words.length <= 3 &&
        words.every((w) => RegExp(r'^[A-ZĄĆĘŁŃÓŚŹŻ][a-ząćęłńóśźż\-]+$').hasMatch(w));
  }

  /// Mean of best per-token similarity (recall of answer tokens), weighted by
  /// token length so tiny tokens matter less.
  static double _coverage(List<String> ans, List<String> heard) {
    if (ans.isEmpty) return 0;
    if (heard.isEmpty) return 0;
    double sum = 0, wsum = 0;
    for (final a in ans) {
      final w = min(a.length, 8).toDouble();
      final best = heard.map((h) => _tokenSim(a, h)).fold<double>(0, max);
      sum += best * w;
      wsum += w;
    }
    return wsum == 0 ? 0 : sum / wsum;
  }

  /// Token similarity tolerant to Polish inflection (shared stem, short
  /// differing endings) and to recognition typos (Levenshtein).
  static double tokenSim(String a, String b) => _tokenSim(a, b);

  static double _tokenSim(String a, String b) {
    if (a == b) return 1;
    if (RegExp(r'^\d+$').hasMatch(a) || RegExp(r'^\d+$').hasMatch(b)) return 0;
    final minLen = min(a.length, b.length);
    if (minLen >= 3) {
      var p = 0;
      while (p < minLen && a.codeUnitAt(p) == b.codeUnitAt(p)) {
        p++;
      }
      final need = max(minLen >= 4 ? 4 : 3, minLen - 2);
      if (p >= need && a.length - p <= 3 && b.length - p <= 3) {
        return 0.92; // same stem, different ending (odmiana)
      }
    }
    return _sim(a, b);
  }

  static double _sim(String a, String b) {
    if (a.isEmpty && b.isEmpty) return 1;
    final d = levenshtein(a, b);
    return 1 - d / max(a.length, b.length);
  }

  static int levenshtein(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    var prev = List<int>.generate(b.length + 1, (i) => i);
    var cur = List<int>.filled(b.length + 1, 0);
    for (var i = 1; i <= a.length; i++) {
      cur[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        cur[j] = min(min(cur[j - 1] + 1, prev[j] + 1), prev[j - 1] + cost);
      }
      final t = prev;
      prev = cur;
      cur = t;
    }
    return prev[b.length];
  }

  // ───────────────────────────── yes / no ──────────────────────────────
  static const _yes = {'tak', 'owszem', 'oczywiscie', 'jasne', 'zgadza', 'prawda'};
  static const _no = {'nie', 'skad', 'nigdy', 'falsz', 'nieprawda'};

  static bool? _yesNo(List<String> t, {bool anywhere = false}) {
    if (t.isEmpty) return null;
    if (!anywhere) {
      if (t.first == 'tak') return true;
      if (t.first == 'nie') return false;
      return null;
    }
    final hasYes = t.any(_yes.contains);
    final hasNo = t.any(_no.contains);
    if (hasYes == hasNo) {
      if (hasYes) {
        // "tak, nie wiem" – take the first one said
        final iy = t.indexWhere(_yes.contains);
        final ino = t.indexWhere(_no.contains);
        return iy < ino;
      }
      return null;
    }
    return hasYes;
  }

  // ──────────────────────────── normalisation ───────────────────────────
  static const _diacritics = {
    'ą': 'a', 'ć': 'c', 'ę': 'e', 'ł': 'l', 'ń': 'n', 'ó': 'o', 'ś': 's',
    'ź': 'z', 'ż': 'z', 'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'é': 'e',
    'è': 'e', 'ê': 'e', 'ë': 'e', 'í': 'i', 'ï': 'i', 'î': 'i', 'ö': 'o',
    'ô': 'o', 'ú': 'u', 'ü': 'u', 'û': 'u', 'ç': 'c', 'ñ': 'n', 'š': 's',
    'č': 'c', 'ř': 'r', 'ž': 'z', 'ý': 'y', 'ě': 'e', 'ß': 'ss',
  };

  /// Words carrying no meaning for judging (prepositions, fillers, units of
  /// time that answers often include: "W 1938 roku").
  static const stopwords = {
    'w', 'we', 'z', 'ze', 'na', 'do', 'od', 'o', 'i', 'a', 'oraz', 'u', 'po',
    'przy', 'dla', 'pod', 'nad', 'przez', 'za', 'to', 'jest', 'sa', 'ten',
    'ta', 'te', 'roku', 'rok', 'r', 'chyba', 'moze', 'mysle', 'no',
    'yyy', 'eee', 'hmm', 'odpowiedz', 'brzmi', 'wiec', 'the', 'czyli', 'sie',
    'byl', 'byla', 'bylo', 'jak', 'tam', 'tu', 'taki', 'taka', 'takie', 'ok',
  };

  /// Lower-case, strip diacritics and punctuation, convert Polish number
  /// words to digits, drop stop-words. With [romans] the Roman numerals
  /// (length ≥ 2, or a lone "I"–"V" after a name) are converted to digits.
  static List<String> tokens(String s, {bool romans = false}) {
    var t = s.toLowerCase();
    final sb = StringBuffer();
    for (final r in t.runes) {
      final ch = String.fromCharCode(r);
      sb.write(_diacritics[ch] ?? ch);
    }
    t = sb.toString()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
    if (t.isEmpty) return const [];
    var list = t.split(' ');
    if (romans) {
      list = [
        for (final w in list)
          (w.length >= 2 || list.length == 1) ? (_roman(w)?.toString() ?? w) : w
      ];
    }
    list = _numberWords(list);
    final filtered = list.where((w) => !stopwords.contains(w)).toList();
    // answers like "W", "po", "to i to" consist only of stop-words – keep them
    return filtered.isEmpty ? list : filtered;
  }

  static int? _roman(String w) {
    if (!RegExp(r'^m{0,3}(cm|cd|d?c{0,3})(xc|xl|l?x{0,3})(ix|iv|v?i{0,3})$').hasMatch(w)) {
      return null;
    }
    const vals = {'i': 1, 'v': 5, 'x': 10, 'l': 50, 'c': 100, 'd': 500, 'm': 1000};
    var total = 0;
    for (var i = 0; i < w.length; i++) {
      final v = vals[w[i]]!;
      final next = i + 1 < w.length ? vals[w[i + 1]]! : 0;
      total += v < next ? -v : v;
    }
    return total == 0 ? null : total;
  }

  // ───────────────────────────── number words ───────────────────────────
  static const Map<String, int> _cardinals = {
    'zero': 0, 'jeden': 1, 'jedna': 1, 'jedno': 1, 'jednego': 1, 'jednej': 1,
    'dwa': 2, 'dwie': 2, 'dwoch': 2, 'dwu': 2, 'dwoje': 2, 'trzy': 3, 'trzech': 3, 'troje': 3,
    'cztery': 4, 'czterech': 4, 'czworo': 4, 'piec': 5, 'pieciu': 5, 'szesc': 6, 'szesciu': 6,
    'siedem': 7, 'siedmiu': 7, 'osiem': 8, 'osmiu': 8, 'dziewiec': 9, 'dziewieciu': 9,
    'dziesiec': 10, 'dziesieciu': 10, 'jedenascie': 11, 'dwanascie': 12, 'trzynascie': 13,
    'czternascie': 14, 'pietnascie': 15, 'szesnascie': 16, 'siedemnascie': 17,
    'osiemnascie': 18, 'dziewietnascie': 19, 'dwadziescia': 20, 'trzydziesci': 30,
    'czterdziesci': 40, 'piecdziesiat': 50, 'szescdziesiat': 60, 'siedemdziesiat': 70,
    'osiemdziesiat': 80, 'dziewiecdziesiat': 90, 'sto': 100, 'stu': 100, 'dwiescie': 200,
    'trzysta': 300, 'czterysta': 400, 'piecset': 500, 'szescset': 600, 'siedemset': 700,
    'osiemset': 800, 'dziewiecset': 900,
  };

  static const Map<String, int> _multipliers = {
    'tysiac': 1000, 'tysiace': 1000, 'tysiecy': 1000, 'tysiaca': 1000,
    'milion': 1000000, 'miliony': 1000000, 'milionow': 1000000, 'miliona': 1000000,
    'miliard': 1000000000, 'miliardy': 1000000000, 'miliardow': 1000000000,
  };

  // ordinal & inflected stems (longest first when matching)
  static const List<MapEntry<String, int>> _stems = [
    MapEntry('dziewiecdziesiat', 90), MapEntry('osiemdziesiat', 80),
    MapEntry('siedemdziesiat', 70), MapEntry('szescdziesiat', 60),
    MapEntry('piecdziesiat', 50), MapEntry('dziewietnast', 19),
    MapEntry('siedemnast', 17), MapEntry('osiemnast', 18), MapEntry('czterdziest', 40),
    MapEntry('trzydziest', 30), MapEntry('dwudziest', 20), MapEntry('czternast', 14),
    MapEntry('pietnast', 15), MapEntry('szesnast', 16), MapEntry('trzynast', 13),
    MapEntry('jedenast', 11), MapEntry('dwunast', 12), MapEntry('dziewiat', 9),
    MapEntry('dziesiat', 10), MapEntry('pierwsz', 1), MapEntry('czwart', 4),
    MapEntry('trzec', 3), MapEntry('drug', 2), MapEntry('piat', 5), MapEntry('szost', 6),
    MapEntry('siodm', 7), MapEntry('osm', 8), MapEntry('setn', 100),
  ];

  static const _notNumbers = {
    'piatek', 'piatku', 'piatki', 'piatkow', 'czwartek', 'czwartku', 'czwartki',
    'drugs', 'osmoza', 'setny',
  };

  static int? _wordValue(String w) {
    if (_notNumbers.contains(w)) return w == 'setny' ? 100 : null;
    final c = _cardinals[w];
    if (c != null) return c;
    for (final e in _stems) {
      if (w.startsWith(e.key) && w.length - e.key.length <= 3) {
        return e.value;
      }
    }
    return null;
  }

  static int _class(int v) => v < 10 ? 1 : (v < 100 ? 2 : 3);

  /// Converts sequences like "tysiac dziewiecset trzydziestym osmym" → "1938",
  /// "trzy czwarte" → "3 4", "dwadziescia trzy" → "23".
  static List<String> _numberWords(List<String> words) {
    final out = <String>[];
    int total = 0, current = 0, lastClass = 99;
    bool active = false;

    void flush() {
      if (active) out.add((total + current).toString());
      total = 0;
      current = 0;
      lastClass = 99;
      active = false;
    }

    for (final w in words) {
      final mult = _multipliers[w];
      if (mult != null) {
        current = (current == 0 ? 1 : current) * mult;
        total += current;
        current = 0;
        lastClass = 4;
        active = true;
        continue;
      }
      final v = _wordValue(w);
      if (v == null) {
        flush();
        out.add(w);
        continue;
      }
      final cls = _class(v);
      if (active && current != 0 && cls >= lastClass) flush();
      current += v;
      lastClass = cls;
      active = true;
    }
    flush();
    return out;
  }
}

class _Alt {
  final List<String> tokens;
  final bool person;
  const _Alt(this.tokens, this.person);
}
