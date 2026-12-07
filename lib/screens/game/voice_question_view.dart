// ===============================
//  file: lib/screens/game/voice_question_view.dart
// ===============================
//
// Voice mode for one question: read player name + question (TTS), listen for
// the answer (STT), judge it locally or – when unsure – with Gemini, show the
// verdict on screen (no spoken verdict — the correct/wrong sound is enough)
// and hand it to GameController.answer(). The host can repeat the question,
// override the verdict or pause at any time.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';

import '../../controllers/game_contoller.dart';
import '../../models/game_settings.dart';
import '../../voice/answer_matcher.dart';
import '../../voice/gemini_judge.dart';
import '../../voice/mic_permission.dart';
import '../../theme/app_theme.dart';
import '../../voice/voice_engine.dart';
import '../../widgets/studio.dart';

enum _Stage { preparing, reading, listening, judging, verdict, paused, failed }

class VoiceQuestionView extends StatefulWidget {
  const VoiceQuestionView({super.key});

  @override
  State<VoiceQuestionView> createState() => _VoiceQuestionViewState();
}

class _VoiceQuestionViewState extends State<VoiceQuestionView> {
  static const _verdictSeconds = 3; // pause before the next player (no spoken verdict)

  final _engine = VoiceEngine.instance;
  final _gemini = GeminiJudge();

  late final GameController _ctrl;
  late final GameSettings _gs;

  _Stage _stage = _Stage.preparing;
  int _gen = 0; // bumps on every restart → stale async steps bail out

  Timer? _countdown;
  int _remaining = 0;

  Timer? _advance;
  int _advanceLeft = 0;

  String _heard = '';
  List<String> _heardAlternates = const [];
  bool _listenRestartPending = false;

  bool? _verdict;
  bool _aiDecided = false;
  bool _overridden = false;
  bool _timedOut = false;
  String? _note;

  @override
  void initState() {
    super.initState();
    _ctrl = context.read<GameController>();
    _gs = context.read<GameSettings>();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _gen++;
    _countdown?.cancel();
    _advance?.cancel();
    _engine.onStatus = null;
    _engine.onError = null;
    _engine.stopAll();
    super.dispose();
  }

  int get _answerSeconds => _gs.timeSeconds.clamp(5, 120);

  // ────────────────────────────── flow ──────────────────────────────
  Future<void> _start() async {
    final gen = ++_gen;
    _countdown?.cancel();
    _advance?.cancel();
    await _engine.stopAll();
    if (!mounted || gen != _gen) return;
    setState(() {
      _stage = _Stage.preparing;
      _heard = '';
      _heardAlternates = const [];
      _verdict = null;
      _aiDecided = false;
      _overridden = false;
      _timedOut = false;
      _note = null;
      _remaining = _answerSeconds;
    });

    // microphone permission (explained in Polish before the system dialog)
    if (!mounted || gen != _gen) return;
    final micOk = await ensureMicPermission(context);
    if (!mounted || gen != _gen) return;
    if (!micOk || !await _engine.initStt()) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _stage = _Stage.failed;
        _note = micOk
            ? 'Rozpoznawanie mowy jest niedostępne na tym telefonie. Oceniaj przyciskami.'
            : 'Brak dostępu do mikrofonu. Oceniaj przyciskami albo nadaj uprawnienie.';
      });
      return;
    }

    // Do not start TTS over the start jingle or a correct/wrong/eliminated
    // signal. Music-question clips are played after the question is read.
    await _ctrl.waitForAppSound();
    if (!mounted || gen != _gen) return;

    final q = _ctrl.currentQuestion;
    final p = _ctrl.currentPlayer;
    if (q == null || p == null) return;

    setState(() => _stage = _Stage.reading);
    // Speak the name, then a short pause (as if a full stop), then the question.
    await _engine.speak(VoiceEngine.speakable(p.name));
    if (!mounted || gen != _gen) return;
    await Future.delayed(const Duration(milliseconds: 600));
    if (!mounted || gen != _gen) return;
    await _engine.speak(VoiceEngine.speakable(q.text));
    if (!mounted || gen != _gen) return;

    if (q.musicAsset != null && _gs.soundEnabled) {
      await _ctrl.playClipAndWait(q.musicAsset!);
      if (!mounted || gen != _gen) return;
    }

    await Future.delayed(const Duration(milliseconds: 250));
    if (!mounted || gen != _gen) return;
    _startListening(gen);
  }

  void _startListening(int gen) {
    setState(() {
      _stage = _Stage.listening;
      _remaining = _answerSeconds;
    });
    _engine.onStatus = (s) => _onSttStatus(gen, s);
    _engine.onError = (e) => _onSttError(gen, e);

    _countdown = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || gen != _gen) {
        t.cancel();
        return;
      }
      if (_remaining <= 1) {
        t.cancel();
        setState(() => _remaining = 0);
        _onTimeUp(gen);
      } else {
        setState(() => _remaining--);
      }
    });
    _listen(gen);
  }

  Future<void> _listen(int gen) async {
    if (!mounted || gen != _gen || _stage != _Stage.listening) return;
    _listenRestartPending = false;
    await _engine.listen(
      listenFor: Duration(seconds: _remaining + 1),
      onResult: (r) => _onResult(gen, r),
    );
  }

  void _restartListening(int gen) {
    if (_listenRestartPending) return;
    _listenRestartPending = true;
    Future.delayed(const Duration(milliseconds: 350), () {
      if (!mounted || gen != _gen || _stage != _Stage.listening || _remaining <= 0) return;
      if (_engine.isListening) {
        _listenRestartPending = false;
        return;
      }
      _listen(gen);
    });
  }

  void _onResult(int gen, SpeechRecognitionResult r) {
    if (!mounted || gen != _gen || _stage != _Stage.listening) return;
    setState(() {
      _heard = r.recognizedWords;
      _heardAlternates = r.alternates.map((a) => a.recognizedWords).toList();
    });
    if (r.finalResult && r.recognizedWords.trim().isNotEmpty) {
      _judge(gen);
    }
  }

  void _onSttStatus(int gen, String status) {
    if (!mounted || gen != _gen || _stage != _Stage.listening) return;
    if (status == 'done' || status == 'notListening') {
      if (_heard.trim().isNotEmpty) {
        // recogniser stopped with a partial result – take it
        Future.delayed(const Duration(milliseconds: 400), () {
          if (mounted && gen == _gen && _stage == _Stage.listening) _judge(gen);
        });
      } else {
        _restartListening(gen); // silence so far – keep listening until 0 s
      }
    }
  }

  void _onSttError(int gen, SpeechRecognitionError e) {
    if (!mounted || gen != _gen || _stage != _Stage.listening) return;
    const transient = {
      'error_no_match', 'error_speech_timeout', 'error_busy', 'error_client',
      'error_recognizer_busy', 'error_server_disconnected', 'error_too_many_requests',
    };
    if (transient.contains(e.errorMsg) || !e.permanent) {
      if (_heard.trim().isEmpty) _restartListening(gen);
      return;
    }
    setState(() => _note = 'Problem z rozpoznawaniem mowy (${e.errorMsg}). Możesz ocenić przyciskami.');
    _restartListening(gen);
  }

  void _onTimeUp(int gen) {
    if (!mounted || gen != _gen || _stage != _Stage.listening) return;
    if (_heard.trim().isNotEmpty) {
      _judge(gen); // the player was mid-answer when time ran out
    } else {
      _engine.stopListening();
      _timedOut = true;
      _showVerdict(gen, false, ai: false);
    }
  }

  Future<void> _judge(int gen) async {
    if (!mounted || gen != _gen || _stage != _Stage.listening) return;
    _stage = _Stage.judging; // claim it synchronously – no double judging
    _countdown?.cancel();
    await _engine.stopListening();
    if (!mounted || gen != _gen) return;
    final q = _ctrl.currentQuestion;
    if (q == null) return;

    // best local verdict over all recogniser alternatives
    final candidates = <String>{_heard, ..._heardAlternates}
        .where((s) => s.trim().isNotEmpty)
        .toList();
    MatchResult? best;
    String bestText = _heard;
    for (final c in candidates) {
      final r = AnswerMatcher.judge(q.answer, c);
      final better = best == null ||
          (r.verdict == LocalVerdict.correct && best.verdict != LocalVerdict.correct) ||
          (r.verdict == best.verdict && r.score > best.score) ||
          (best.verdict == LocalVerdict.wrong && r.verdict == LocalVerdict.uncertain);
      if (better) {
        best = r;
        bestText = c;
      }
    }
    best ??= const MatchResult(LocalVerdict.wrong, 0, 'brak odpowiedzi');

    if (best.verdict != LocalVerdict.uncertain) {
      _showVerdict(gen, best.verdict == LocalVerdict.correct, ai: false);
      return;
    }

    setState(() {}); // show "Pytam AI…" 
    final key = await _gs.readAiToken();
    if (!mounted || gen != _gen) return;
    if (key == null) {
      _note = 'Brak tokena AI – oceniono lokalnie';
      _showVerdict(gen, best.fallbackCorrect, ai: false);
      return;
    }
    final ai = await _gemini.judge(
      apiKey: key,
      question: q.text,
      correctAnswer: q.answer,
      heard: bestText,
    );
    if (!mounted || gen != _gen) return;
    if (ai.correct == null) {
      _note = ai.note;
      _showVerdict(gen, best.fallbackCorrect, ai: false);
    } else {
      _showVerdict(gen, ai.correct!, ai: true);
    }
  }

  void _showVerdict(int gen, bool correct, {required bool ai}) {
    if (!mounted || gen != _gen) return;
    setState(() {
      _stage = _Stage.verdict;
      _verdict = correct;
      _aiDecided = ai;
    });
    if (!mounted || gen != _gen || _stage != _Stage.verdict) return;
    _startAdvance(gen, _verdictSeconds);
  }

  void _startAdvance(int gen, int seconds) {
    _advance?.cancel();
    setState(() => _advanceLeft = seconds);
    _advance = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || gen != _gen) {
        t.cancel();
        return;
      }
      if (_advanceLeft <= 1) {
        t.cancel();
        _commit();
      } else {
        setState(() => _advanceLeft--);
      }
    });
  }

  void _commit([bool? forced]) {
    final v = forced ?? _verdict;
    if (v == null) return;
    _gen++;
    _countdown?.cancel();
    _advance?.cancel();
    _engine.stopAll();
    _ctrl.answer(v); // existing rules: lives, points, tournament rounds…
  }

  // ─────────────────────────── host actions ───────────────────────────
  void _override() {
    if (_verdict == null) return;
    final gen = _gen;
    _engine.stopSpeaking();
    setState(() {
      _verdict = !_verdict!;
      _overridden = true;
    });
    _startAdvance(gen, 3);
  }

  void _pauseVerdict() {
    _advance?.cancel();
    _engine.stopSpeaking();
    setState(() => _advanceLeft = 0);
  }

  void _pause() {
    _gen++;
    _countdown?.cancel();
    _advance?.cancel();
    _engine.stopAll();
    setState(() => _stage = _Stage.paused);
  }

  // ─────────────────────────────── UI ────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<GameController>();
    final q = ctrl.currentQuestion;
    final p = ctrl.currentPlayer;
    if (q == null || p == null) return const SizedBox.shrink();
    final t = Theme.of(context);
    final s = context.studio;
    final wide = MediaQuery.sizeOf(context).width >= 600;

    String capitalize(String s) => s.isNotEmpty ? s[0].toUpperCase() + s.substring(1) : s;

    Widget stageIndicator() {
      switch (_stage) {
        case _Stage.preparing:
          return const _StatusRow(icon: Icons.hourglass_top, text: 'Przygotowuję…');
        case _Stage.reading:
          return const _StatusRow(icon: Icons.record_voice_over, text: 'Czytam pytanie…', pulse: true);
        case _Stage.listening:
          return _ListeningIndicator(remaining: _remaining, total: _answerSeconds);
        case _Stage.judging:
          return const _StatusRow(icon: Icons.psychology, text: 'Pytam AI o ocenę…', busy: true);
        case _Stage.paused:
          return const _StatusRow(icon: Icons.pause_circle, text: 'Wstrzymano');
        case _Stage.failed:
          return const _StatusRow(icon: Icons.mic_off, text: 'Tryb głosowy niedostępny');
        case _Stage.verdict:
          final ok = _verdict == true;
          final c = ok ? s.good : s.bad;
          return StudioCard(
            color: c.withValues(alpha: 0.14),
            borderColor: c.withValues(alpha: 0.8),
            shadows: [BoxShadow(color: c.withValues(alpha: s.dark ? 0.30 : 0.18), blurRadius: 26)],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(ok ? Icons.check_circle : Icons.cancel, color: c, size: 36),
                  const SizedBox(width: Gap.m),
                  Expanded(
                    child: Text(ok ? 'Dobra odpowiedź' : (_timedOut ? 'Czas minął – zła' : 'Zła odpowiedź'),
                        style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: c)),
                  ),
                ]),
                const SizedBox(height: Gap.s),
                Text(_overridden
                    ? 'Ocena zmieniona ręcznie'
                    : (_aiDecided ? 'Oceniło AI (Gemini)' : 'Oceniła aplikacja'),
                    style: t.textTheme.bodySmall),
                if (!ok) ...[
                  const SizedBox(height: Gap.s),
                  Text('Poprawna odpowiedź: ${q.answer}',
                      style: t.textTheme.titleMedium?.copyWith(color: s.good, fontWeight: FontWeight.w700)),
                ],
                if (_advanceLeft > 0) ...[
                  const SizedBox(height: Gap.s),
                  Text('Dalej za $_advanceLeft s', style: t.textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
                ],
              ],
            ),
          );
      }
    }

    final listeningOrFailed = _stage == _Stage.listening || _stage == _Stage.failed ||
        _stage == _Stage.reading || _stage == _Stage.preparing || _stage == _Stage.judging;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            PlayerAvatar(image: p.icon, radius: 26),
            const SizedBox(width: Gap.m),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Odpowiada:', style: t.textTheme.labelSmall),
                Text(p.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              ]),
            ),
            const Pill('Tryb głosowy', icon: Icons.mic),
          ]),
          const SizedBox(height: Gap.l),
          StudioCard(
            padding: EdgeInsets.all(wide ? Gap.xl : Gap.l + 2),
            borderColor: t.colorScheme.primary.withValues(alpha: 0.55),
            shadows: [BoxShadow(color: s.glow, blurRadius: 30, offset: const Offset(0, 8))],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (q.category.isNotEmpty) ...[
                  Pill(q.category, icon: Icons.category_outlined),
                  const SizedBox(height: Gap.m),
                ],
                Text(capitalize(q.text),
                    style: t.textTheme.headlineSmall?.copyWith(fontSize: wide ? 28 : 23, height: 1.35)),
              ],
            ),
          ),
          const SizedBox(height: Gap.l),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topCenter,
            child: stageIndicator(),
          ),
          if (_heard.isNotEmpty || _stage == _Stage.listening) ...[
            const SizedBox(height: Gap.m),
            Text(_heard.isEmpty ? 'Słyszę: …' : 'Słyszę: „$_heard”',
                style: t.textTheme.titleMedium?.copyWith(fontStyle: FontStyle.italic, fontWeight: FontWeight.w500)),
          ],
          if (_note != null) ...[
            const SizedBox(height: Gap.s),
            Text(_note!, style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.error)),
          ],
          const SizedBox(height: Gap.l),
          if (_stage == _Stage.verdict)
            Wrap(spacing: Gap.m, runSpacing: Gap.s, children: [
              CtaButton(
                icon: Icons.skip_next,
                label: 'Dalej',
                onPressed: () => _commit(),
              ),
              OutlinedButton.icon(
                icon: Icon(_verdict == true ? Icons.cancel : Icons.check_circle),
                label: Text(_verdict == true ? 'Zmień na złą' : 'Zmień na dobrą'),
                onPressed: _override,
                style: OutlinedButton.styleFrom(
                  foregroundColor: _verdict == true ? s.bad : s.good,
                  side: BorderSide(color: (_verdict == true ? s.bad : s.good).withValues(alpha: 0.8), width: 1.4),
                  minimumSize: const Size(0, 52),
                ),
              ),
              if (_advanceLeft > 0)
                OutlinedButton.icon(
                  icon: const Icon(Icons.pause),
                  label: const Text('Zatrzymaj'),
                  onPressed: _pauseVerdict,
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
                ),
            ]),
          if (listeningOrFailed)
            Row(children: [
              Expanded(
                child: VerdictButton(
                  good: true,
                  icon: Icons.check_circle,
                  label: 'Dobra',
                  onPressed: () => _commit(true),
                ),
              ),
              const SizedBox(width: Gap.m),
              Expanded(
                child: VerdictButton(
                  good: false,
                  icon: Icons.cancel,
                  label: 'Zła',
                  onPressed: () => _commit(false),
                ),
              ),
            ]),
          const SizedBox(height: Gap.l),
          Wrap(spacing: Gap.m, runSpacing: Gap.s, children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.replay),
              label: Text(_stage == _Stage.paused ? 'Wznów (czytaj od nowa)' : 'Powtórz pytanie'),
              onPressed: _stage == _Stage.verdict ? null : _start,
            ),
            if (_stage != _Stage.paused && _stage != _Stage.verdict)
              OutlinedButton.icon(
                icon: const Icon(Icons.pause),
                label: const Text('Pauza'),
                onPressed: _pause,
              ),
            OutlinedButton.icon(
              icon: const Icon(Icons.skip_next),
              label: const Text('Inne pytanie'),
              onPressed: () {
                _pause();
                ctrl.ask(p);
              },
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.grid_view),
              label: const Text('Lista graczy'),
              onPressed: () {
                _pause();
                ctrl.pauseVoice();
              },
            ),
          ]),
          const SizedBox(height: Gap.m),
        ],
      ),
    );
  }
}

class _StatusRow extends StatefulWidget {
  final IconData icon;
  final String text;
  final bool busy;
  final bool pulse;
  const _StatusRow({required this.icon, required this.text, this.busy = false, this.pulse = false});

  @override
  State<_StatusRow> createState() => _StatusRowState();
}

class _StatusRowState extends State<_StatusRow> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    if (widget.pulse) _c.repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return StudioCard(
      radius: Radii.m,
      padding: const EdgeInsets.symmetric(horizontal: Gap.l, vertical: Gap.m),
      child: Row(children: [
        FadeTransition(
          opacity: widget.pulse ? Tween(begin: 0.45, end: 1.0).animate(_c) : const AlwaysStoppedAnimation(1.0),
          child: Icon(widget.icon, size: 28, color: t.colorScheme.primary),
        ),
        const SizedBox(width: Gap.m),
        Expanded(child: Text(widget.text, style: t.textTheme.titleMedium)),
        if (widget.busy) const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)),
      ]),
    );
  }
}

class _ListeningIndicator extends StatefulWidget {
  final int remaining;
  final int total;
  const _ListeningIndicator({required this.remaining, required this.total});

  @override
  State<_ListeningIndicator> createState() => _ListeningIndicatorState();
}

class _ListeningIndicatorState extends State<_ListeningIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
        ..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = context.studio;
    final low = widget.remaining <= 3;
    final c = low ? s.bad : t.colorScheme.primary;
    return StudioCard(
      padding: const EdgeInsets.symmetric(horizontal: Gap.l, vertical: Gap.m),
      borderColor: c.withValues(alpha: 0.7),
      child: Row(children: [
        AnimatedBuilder(
          animation: _pulse,
          builder: (context, child) => Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: s.bad.withValues(alpha: 0.25 + 0.35 * _pulse.value), blurRadius: 10 + 14 * _pulse.value)],
            ),
            child: Transform.scale(scale: 0.94 + 0.12 * _pulse.value, child: child),
          ),
          child: CircleAvatar(
            radius: 26,
            backgroundColor: s.bad,
            child: Icon(Icons.mic, color: s.dark ? const Color(0xFF2A0610) : Colors.white, size: 28),
          ),
        ),
        const SizedBox(width: Gap.l),
        Expanded(
          child: Text('Słucham odpowiedzi…', style: t.textTheme.titleMedium?.copyWith(fontSize: 17)),
        ),
        const SizedBox(width: Gap.m),
        CountdownRing(remaining: widget.remaining, total: widget.total, size: 64, caption: 's'),
      ]),
    );
  }
}
