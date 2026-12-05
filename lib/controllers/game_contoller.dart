// ===============================
//  file: lib/controllers/game_controller.dart
// ===============================
import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:jeden_z_dziesieciu/models/game_settings.dart';
import 'package:jeden_z_dziesieciu/models/highscore_entry.dart';
import 'package:jeden_z_dziesieciu/models/player.dart';
import 'package:jeden_z_dziesieciu/repositories/question_repository.dart';
import 'package:jeden_z_dziesieciu/services/highscore_service.dart';

import '../models/question.dart';
import '../services/audio_service.dart';
import '../services/player_store.dart';


/// Logical stages of the game. The UI decides which widget to show for each
/// phase. Mutate through [GameController.setPhase].
enum GamePhase { setupLives, setupPlayers, playing, finished }

/// Active sub-round of a tournament session. Only used when
/// [tournament] is true.
enum TourRound { none, round1, round2, finale }

class GameController extends ChangeNotifier {
  // ────────────────────────────── core state ──────────────────────────────
  GamePhase _phase = GamePhase.setupLives;
  GamePhase get phase => _phase;

  int lives;
  final List<Player> players = [];
  Player? currentPlayer;
  Question? currentQuestion;
  bool showAnswer = false;
  _LastAction? _lastAction;
  bool tournament = false;
  TourRound _tourRound = TourRound.none;
  Player? _lastFinaleWinner;   // who answered last, only in finale

  // Services & helpers
  final GameSettings _settings;
  final QuestionRepository _questions;
  final AudioService _audio;
  int _r1PlayerIdx = 0;

  // Timer
  Timer? _countdown;
  int remainingSeconds = 0;

  int _finaleLeft = 40;
  int get finaleLeft => _finaleLeft;

  // ─────────────────────────────── voice mode ──────────────────────────────
  /// Incremented for every asked question; the voice view keys on it so a
  /// new question always restarts the read → listen → judge cycle.
  int questionSerial = 0;

  /// The host paused voice mode (back to the player grid, no auto-asking).
  bool voicePaused = false;
  int _voiceIdx = 0;

  GameSettings get settings => _settings;
  bool get voiceActive => _settings.voiceMode;

  // public accessors for UI (loading info, counts)
  bool get questionsLoaded => _questions.isReady;
  int  get availableCount   => _questions.availableCount;
  int  get recentCount      => _questions.recentCount;
  _LastAction? get LastAction => _lastAction;
  TourRound get tourRound => _tourRound;

  GameController(this._settings, this._questions)
      : lives = _settings.defaultLives,
        // _questions = QuestionRepository(_settings),
        _audio = AudioService(_settings){
    if (_settings.savePlayers) {
      _restorePlayers();            // ← try reading on start-up
    }
  }

  Future<void> _restorePlayers() async {
    players
      ..clear()
      ..addAll(await PlayerStore.restore());
    // give everybody current number of lives
    for (final p in players) p.lives = lives;
  }

// call this whenever the roster changes
  Future<void> _persistPlayers() async {
    if (_settings.savePlayers) await PlayerStore.save(players);
  }

  // ───────────────────────────── phase helpers ────────────────────────────
  void setPhase(GamePhase p) {
    _phase = p;
    notifyListeners();
  }

  // ──────────────────────────── lives setup (step‑0) ──────────────────────
  void setLives(int v, {bool syncExisting = false}) {
    if (v <= 0) return;
    lives = v;
    if (syncExisting) {
      for (final p in players) {
        p.lives = v;
      }
    }
    notifyListeners();
  }

  void setTournament(bool value) {
    tournament = value;
    if (tournament) {
      setLives(3,syncExisting: true);                         // force 3 lives
    }
    notifyListeners();
  }

  // Removes the last player (if any) and notifies listeners.
  void removeLastPlayer() {
    if (players.isNotEmpty) {
      players.removeLast();
      _persistPlayers();
      notifyListeners();
    }
  }

  // Remove player at arbitrary index
  void removePlayer(int idx) {
    if (idx >= 0 && idx < players.length) {
      players.removeAt(idx);
      _persistPlayers();
      notifyListeners();
    }
  }

  // Skip the current question – go back to the player grid.
  void skipQuestion() {
    _countdown?.cancel();
    currentQuestion   = null;
    showAnswer        = false;
    remainingSeconds  = 0;          // reset the timer
    notifyListeners();
  }

  // ────────────────────────── player setup (step‑1) ───────────────────────
  void addEmptyPlayer() {
    players.add(Player('', const AssetImage('assets/default_icon_new.png'), lives));
    _persistPlayers();
    notifyListeners();
  }

  void updatePlayer(int idx, {String? name, ImageProvider? avatar}) {
    final p = players[idx];
    players[idx] = Player(name ?? p.name, avatar ?? p.icon, p.lives,
        answeredCount: p.answeredCount, correctAnswers: p.correctAnswers, points: p.points);
    _persistPlayers();
    notifyListeners();
  }

  bool get _allPlayersNamed =>
      players.isNotEmpty && players.every((p) => p.name.trim().isNotEmpty);

  void startGame() {
    if (!_allPlayersNamed) return;
    if(_settings.soundEnabled) _audio.playStart();
    setPhase(GamePhase.playing);
    voicePaused = false;
    _voiceIdx = 0;
    if (tournament) {
            _tourRound     = TourRound.round1;
            _r1PlayerIdx   = 0;
            _autoAskNext();
        } else if (voiceActive) {
      // give the start jingle a moment, then the first player gets a question
      Future.delayed(const Duration(milliseconds: 1200), _autoAskVoiceNext);
    }
  }

  /// Voice mode outside tournament: questions go round-robin to players who
  /// are still in the game.
  void _autoAskVoiceNext() {
    if (!voiceActive || voicePaused || tournament) return;
    if (_phase != GamePhase.playing || currentQuestion != null) return;
    final cnt = players.length;
    if (cnt == 0) return;
    for (var tries = 0; tries < cnt; tries++) {
      final candidate = players[_voiceIdx % cnt];
      _voiceIdx = (_voiceIdx + 1) % cnt;
      if (candidate.lives > 0) {
        ask(candidate);
        return;
      }
    }
  }

  /// Leave the current voice question and show the player grid.
  void pauseVoice() {
    voicePaused = true;
    _audio.stop();
    skipQuestion();
  }

  /// Continue voice mode from the grid.
  void resumeVoice() {
    voicePaused = false;
    if (tournament) {
      if (_tourRound == TourRound.round1) _autoAskNext();
      notifyListeners();
    } else {
      _autoAskVoiceNext();
    }
  }

  /// Plays a question's music clip and completes when it ends (max [cap]).
  Future<void> playClipAndWait(String asset, {Duration cap = const Duration(seconds: 25)}) =>
      _audio.playAndWait(asset, cap: cap);

  /// Waits for the start jingle / correct-wrong-eliminated signals to finish
  /// so TTS does not talk over them. Safety timeout if completion never fires.
  Future<void> waitForAppSound({Duration cap = const Duration(seconds: 12)}) =>
      _audio.waitUntilIdle(cap: cap);

  /// Bring the entire game back to the very first screen.
  void reset() {
    // stop timers & sounds
    _countdown?.cancel();
    _audio.stop();                       // or _audio.stop() if you add it

    // reset simple state
    lives           = _settings.defaultLives;
    if(_settings.keepPlayers) {
      for (final p in players){
        p.lives = lives;
        p.answeredCount = 0;
        p.correctAnswers = 0;
        p.points = 0;
      }
    }
    else {
      players.clear();
    }
    currentPlayer   = null;
    currentQuestion = null;
    showAnswer      = false;
    _lastAction     = null;
    remainingSeconds = 0;
    voicePaused     = false;
    _voiceIdx       = 0;
    _finaleLeft = 40;
    _tourRound = TourRound.none;

      // (optional) rebuild question pool in case the user changed filters
      _questions.applyCategorySelection(
        {..._questions.selectedCategories},
        _questions.includeAI,
      );

      // go back to the first phase
      setPhase(GamePhase.setupLives);

  }

  void playClip(String asset) {
    if (_settings.soundEnabled) {
      _audio.playClip(asset);
    } else {
      // _toast = 'Dźwięk jest wyłączony w ustawieniach ⚙️';
      // notifyListeners();
    }
  }

  void _autoAskNext() {
    if (!tournament || _tourRound != TourRound.round1) return;
    if (voiceActive && voicePaused) return;   // host paused voice mode

    // nothing left?
    if (players.where((p) => p.lives > 0).isEmpty) return;

    // ------------------------------------------
    // round-robin search for the NEXT alive guy
    // ------------------------------------------
    int cnt  = players.length;
    int tries = 0;
    while (tries < cnt) {
      // start from current index and wrap around
      final candidate = players[_r1PlayerIdx];
      _r1PlayerIdx = (_r1PlayerIdx + 1) % cnt;
      if (candidate.lives > 0) {
        ask(candidate);
        return;
      }
      tries++;
    }
  }

  void nextAutoQuestion() => _autoAskNext();

  // ───────────────────────────── gameplay (step‑2) ────────────────────────
  Future<void> ask(Player player) async {
    // print('In ask function');
    if (!_questions.isReady) await _questions.load();     // just in case
    if (_questions.availableCount == 0) {
      // should never happen, but prevents a crash
      debugPrint('No questions available!');
      return;
    }
    currentPlayer = player;
    currentQuestion = _questions.next();
    showAnswer = false;
    questionSerial++;
    final idx = players.indexOf(player);
    if (idx >= 0) _voiceIdx = (idx + 1) % players.length;

    // In voice mode the voice view reads the question, plays the clip and
    // runs its own answer countdown (which starts after the reading).
    if (voiceActive) {
      _countdown?.cancel();
      remainingSeconds = 0;
    } else if(currentQuestion!.musicAsset != null){
      if(_settings.soundEnabled){
        _audio.playClip(currentQuestion!.musicAsset!);
      }
    }

    if (_settings.useTimer && !voiceActive) {
      _countdown?.cancel();
      remainingSeconds =
          _settings.timeSeconds + (currentQuestion!.text.length ~/ 10);
      _countdown = Timer.periodic(const Duration(seconds: 1), (t) {
        if (remainingSeconds == 0) {
          t.cancel();
          if(_settings.autoFail) _autoFail();
        } else {
          remainingSeconds--;
          notifyListeners();
        }
      });
    }
    if (tournament && _tourRound == TourRound.finale) {
      _finaleLeft--;
      if (_finaleLeft == 0) {
        // no questions left → everyone eliminated, trigger game-over
        for (final p in players) p.lives = 0;
        _checkGameOver();           // will call playEnd(), save score, etc.
      }
    }
    notifyListeners();
  }

  void revealAnswer() {
    showAnswer = !showAnswer;
    notifyListeners();
  }

  /// Register the player's answer outcome and advance state
  void answer(bool correct) {
    _countdown?.cancel();

    if (correct) {
      if(_settings.soundEnabled) _audio.playCorrect();
      currentPlayer!.correctAnswers++;
      if (tournament && _tourRound == TourRound.finale) {
         final bonus =
             ((currentPlayer == _lastFinaleWinner) && (players.where((p)=> p.lives >0).length>1)) ? 20 : 10; // self-select bonus
         currentPlayer!.points += bonus;
         _lastFinaleWinner = currentPlayer;                  // remember winner
       } else {
         _lastFinaleWinner = null;   // reset streak outside the finale
       }
    } else {
      _lastFinaleWinner = null;
      currentPlayer!.lives--;
      if (tournament && _tourRound == TourRound.round1) {
        if (currentPlayer!.lives == 1) {
          currentPlayer!.lives--;
        }
      }
      if(_settings.soundEnabled) _audio.playWrong().then((_) {
        if (currentPlayer!.lives == 0) _audio.playEliminated();
      });
    }
    currentPlayer!.answeredCount++;

    _lastAction = _LastAction(currentPlayer!, correct);
    currentQuestion = null;
    showAnswer = false;

    _checkGameOver();
    notifyListeners();
    _autoAskNext();
    if (voiceActive && !tournament) {
      // short pause so the correct/wrong jingle is not talked over
      Future.delayed(const Duration(milliseconds: 1200), _autoAskVoiceNext);
    }
  }

  bool _allAskedTwoTimes() =>
      players.every((p) => p.answeredCount >= 2);

  void _convertLivesToPoints() {
    for (final p in players.where((p)=>p.lives > 0)) {
      p.points += p.lives;     // 1 life → 1 point
      p.lives  = 3;            // reset lives for finale
    }
    // players.removeWhere((p) => p.lives == 0);
  }

  void undoLast() {
    if (_lastAction == null) return;
    final act = _lastAction!;
    if (act.wasCorrect) {
      act.player.correctAnswers--; // revert point
      act.player.lives--;          // give a life penalty
    } else {
      act.player.correctAnswers++; // restore point
      act.player.lives++;          // restore life
    }
    _lastAction = null;
    notifyListeners();
  }

  void _autoFail() => answer(false);

  // ─────────────────────────────── finish ────────────────────────────────
  void _checkGameOver() {
    if(!tournament){
      if (players.every((p) => p.lives <= 0)) {
        if(_settings.soundEnabled) _audio.playEnd();
        _saveHiScore();
        setPhase(GamePhase.finished);
      }
    }
        // ─── TOURNAMENT FLOW ────────────────────────────────────────────
        if (tournament) {
          switch (_tourRound) {
            case TourRound.none:
              break;
            case TourRound.round1:
              final survivors = players.where((p) => p.lives > 0).length;
              if (survivors <= 3) {
                _tourRound = TourRound.finale;       // directly to finale
                _convertLivesToPoints();
                setPhase(GamePhase.playing);         // still playing
              } else if (_allAskedTwoTimes()) {
                _tourRound = TourRound.round2;
                setPhase(GamePhase.playing);
              }
              break;

            case TourRound.round2:
              final alive = players.where((p) => p.lives > 0).length;
              if (alive <= 3) {
                _tourRound = TourRound.finale;
                _convertLivesToPoints();
              }
              break;

            case TourRound.finale:
              if (players.where((p) => p.lives > 0).length == 0) {
                _audio.playEnd();
                _saveHiScore();
                setPhase(GamePhase.finished);
              }
              break;
          }
        }
  }

  Future<void> _saveHiScore() async {
    final now = DateTime.now();
    /* ------------ decide winners according to current mode ------------ */
    Iterable<Player> winners;

    if (!tournament) {
      // ── Normal mode: highest correct answers wins ────────────────────
      final best = players.map((p) => p.correctAnswers).reduce(max);
      winners     = players.where((p) => p.correctAnswers == best);

    } else {
      // ── Tournament mode ──────────────────────────────────────────────
      if (_tourRound == TourRound.finale && _finaleLeft <= 0) {
        // 40-question quota exhausted → choose by POINTS
        final topPts = players.map((p) => p.points).reduce(max);
        winners      = players.where((p) => p.points == topPts);
      } else {
        // Otherwise the finale ended because one player survived.
        // That survivor is simply the player who just answered last.
        winners = [currentPlayer!];
      }
    }

    /* ---------------- persist each winner (same as earlier) ----------- */
    for (final p in winners) {
      final int score    = tournament ? p.points : p.correctAnswers;
      final String bucket = tournament ? 'T' : lives.toString();

      await HighscoreService.add(
        tournament ? -1 : lives,
        HighscoreEntry(p.name, score, now),
      );

      await FirebaseFirestore.instance
          .collection('highscore')
          .doc(bucket)
          .collection('scores')
          .add({
        'name': p.name,
        'score': score,
        'date': FieldValue.serverTimestamp(),
      });
    }
  }

  // ───────────────────────────── cleanup ─────────────────────────────────
  @override
  void dispose() {
    _countdown?.cancel();
    _audio.dispose();
    super.dispose();
  }

}

class _LastAction {
  final Player player;
  final bool wasCorrect; // true -> correct, false -> wrong
  _LastAction(this.player, this.wasCorrect);
}