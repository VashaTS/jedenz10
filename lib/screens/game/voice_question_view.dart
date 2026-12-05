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
import '../../voice/voice_engine.dart';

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
    final scheme = Theme.of(context).colorScheme;

    String capitalize(String s) => s.isNotEmpty ? s[0].toUpperCase() + s.substring(1) : s;

    Widget stageIndicator() {
      switch (_stage) {
        case _Stage.preparing:
          return const _StatusRow(icon: Icons.hourglass_top, text: 'Przygotowuję…');
        case _Stage.reading:
          return const _StatusRow(icon: Icons.record_voice_over, text: 'Czytam pytanie…');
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
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ok ? Colors.green.withValues(alpha: 0.18) : Colors.red.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(ok ? Icons.check_circle : Icons.cancel,
                      color: ok ? Colors.green : Colors.red, size: 32),
                  const SizedBox(width: 8),
                  Text(ok ? 'Dobra odpowiedź' : (_timedOut ? 'Czas minął – zła' : 'Zła odpowiedź'),
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                ]),
                const SizedBox(height: 4),
                Text(_overridden
                    ? 'Ocena zmieniona ręcznie'
                    : (_aiDecided ? 'Oceniło AI (Gemini)' : 'Oceniła aplikacja')),
                if (!ok) Text('Poprawna odpowiedź: ${q.answer}',
                    style: const TextStyle(color: Colors.green, fontWeight: FontWeight.w600)),
                if (_advanceLeft > 0)
                  Text('Dalej za $_advanceLeft s', style: const TextStyle(fontStyle: FontStyle.italic)),
              ],
            ),
          );
      }
    }

    final listeningOrFailed = _stage == _Stage.listening || _stage == _Stage.failed ||
        _stage == _Stage.reading || _stage == _Stage.preparing || _stage == _Stage.judging;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            CircleAvatar(backgroundImage: p.icon),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Odpowiada: ${p.name}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            Chip(
              avatar: const Icon(Icons.mic, size: 18),
              label: const Text('Tryb głosowy'),
              backgroundColor: scheme.secondaryContainer,
            ),
          ]),
          const SizedBox(height: 8),
          if (q.category.isNotEmpty)
            Text('Kategoria: ${q.category}', style: const TextStyle(fontStyle: FontStyle.italic)),
          const SizedBox(height: 6),
          Text(capitalize(q.text), style: const TextStyle(fontSize: 20)),
          const SizedBox(height: 16),
          stageIndicator(),
          const SizedBox(height: 12),
          if (_heard.isNotEmpty || _stage == _Stage.listening)
            Text(_heard.isEmpty ? 'Słyszę: …' : 'Słyszę: „$_heard”',
                style: const TextStyle(fontSize: 18)),
          if (_note != null) ...[
            const SizedBox(height: 6),
            Text(_note!, style: TextStyle(color: scheme.error, fontSize: 13)),
          ],
          const SizedBox(height: 16),
          Wrap(spacing: 12, runSpacing: 8, children: [
            if (_stage == _Stage.verdict) ...[
              ElevatedButton.icon(
                icon: const Icon(Icons.skip_next),
                label: const Text('Dalej'),
                onPressed: () => _commit(),
              ),
              ElevatedButton.icon(
                icon: Icon(_verdict == true ? Icons.cancel : Icons.check_circle),
                label: Text(_verdict == true ? 'Zmień na złą' : 'Zmień na dobrą'),
                onPressed: _override,
                style: ElevatedButton.styleFrom(
                    backgroundColor: _verdict == true ? Colors.red : Colors.green,
                    foregroundColor: Colors.white),
              ),
              if (_advanceLeft > 0)
                OutlinedButton.icon(
                  icon: const Icon(Icons.pause),
                  label: const Text('Zatrzymaj'),
                  onPressed: _pauseVerdict,
                ),
            ],
            if (listeningOrFailed) ...[
              ElevatedButton.icon(
                icon: const Icon(Icons.check_circle),
                label: const Text('Dobra'),
                onPressed: () => _commit(true),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.cancel),
                label: const Text('Zła'),
                onPressed: () => _commit(false),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
              ),
            ],
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 12, runSpacing: 8, children: [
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
        ],
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  final IconData icon;
  final String text;
  final bool busy;
  const _StatusRow({required this.icon, required this.text, this.busy = false});

  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, size: 28),
        const SizedBox(width: 8),
        Text(text, style: const TextStyle(fontSize: 18)),
        if (busy) ...[
          const SizedBox(width: 12),
          const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
        ],
      ]);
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
    final low = widget.remaining <= 3;
    return Row(children: [
      ScaleTransition(
        scale: Tween(begin: 0.85, end: 1.15).animate(_pulse),
        child: const CircleAvatar(
          radius: 22,
          backgroundColor: Colors.redAccent,
          child: Icon(Icons.mic, color: Colors.white),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Słucham odpowiedzi…', style: TextStyle(fontSize: 18)),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: widget.total == 0 ? 0 : widget.remaining / widget.total,
            color: low ? Colors.red : null,
          ),
        ]),
      ),
      const SizedBox(width: 12),
      Text('${widget.remaining} s',
          style: TextStyle(
              fontSize: 24, fontWeight: FontWeight.bold, color: low ? Colors.red : null)),
    ]);
  }
}
