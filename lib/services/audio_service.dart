// ===============================
//  file: lib/services/audio_service.dart
// ===============================
import 'dart:async';

import 'package:audioplayers/audioplayers.dart';

import '../models/game_settings.dart';

class AudioService {
  final GameSettings _settings;
  final AudioPlayer _player = AudioPlayer();
  AudioService(this._settings);

  Future<void> playClip(String asset) async {
    if (!_settings.soundEnabled) return;
    await _player.stop();
    await _player.play(AssetSource(asset));
  }

  /// Plays [asset] and completes when playback ends (or after [cap]).
  Future<void> playAndWait(String asset, {Duration cap = const Duration(seconds: 25)}) async {
    if (!_settings.soundEnabled) return;
    await _player.stop();
    final done = _player.onPlayerComplete.first;
    await _player.play(AssetSource(asset));
    await done.timeout(cap, onTimeout: () {});
    await _player.stop();
  }

  Future<void> playStart()        => playClip('start.mp3');
  Future<void> playEnd()          => playClip('end.mp3');
  Future<void> playCorrect()      => playClip('correct.mp3');
  Future<void> playWrong()        => playClip('wrong.mp3');     // ❗ now returns Future
  Future<void> playEliminated()   => playClip('eliminated.mp3'); // ← new short jingle

  /// Completes when the current app sound (start jingle, correct/wrong,
  /// eliminated, etc.) has finished, or after [cap] if completion never
  /// arrives. Returns immediately when nothing is playing. A short settle
  /// delay catches a jingle that starts right after the previous one ends
  /// (e.g. wrong → eliminated).
  Future<void> waitUntilIdle({Duration cap = const Duration(seconds: 12)}) async {
    final deadline = DateTime.now().add(cap);
    while (DateTime.now().isBefore(deadline)) {
      if (_player.state != PlayerState.playing) {
        await Future.delayed(const Duration(milliseconds: 120));
        if (_player.state != PlayerState.playing) return;
      }
      final left = deadline.difference(DateTime.now());
      if (left <= Duration.zero) return;
      try {
        await _player.onPlayerStateChanged
            .firstWhere((state) => state != PlayerState.playing)
            .timeout(left);
      } on TimeoutException {
        return;
      } catch (_) {
        return;
      }
    }
  }

  void dispose() => _player.dispose();
  void stop() => _player.stop();
}
