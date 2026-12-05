// ===============================
//  file: lib/voice/voice_engine.dart
// ===============================
//
// Thin singleton wrapper around Android TextToSpeech (flutter_tts) and the
// system SpeechRecognizer (speech_to_text), both in Polish.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

class VoiceEngine {
  VoiceEngine._();
  static final VoiceEngine instance = VoiceEngine._();

  /// Voice mode is built for Android (the platform the user plays on).
  static bool get platformSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  final FlutterTts _tts = FlutterTts();
  final SpeechToText _stt = SpeechToText();

  bool _ttsReady = false;
  bool _sttReady = false;
  bool ttsPolishAvailable = true;
  String? _localeId;

  // Current listeners (one question at a time).
  void Function(String status)? onStatus;
  void Function(SpeechRecognitionError error)? onError;

  Future<void> _initTts() async {
    if (_ttsReady) return;
    try {
      await _tts.awaitSpeakCompletion(true);
      final avail = await _tts.isLanguageAvailable('pl-PL');
      ttsPolishAvailable = avail == true || avail == 1;
      await _tts.setLanguage('pl-PL');
      await _tts.setSpeechRate(0.5);
      await _tts.setPitch(1.0);
    } catch (_) {
      ttsPolishAvailable = false;
    }
    _ttsReady = true;
  }

  /// Returns false when speech recognition is not available on the device
  /// (no recogniser installed or microphone permission denied).
  Future<bool> initStt() async {
    if (_sttReady) return true;
    try {
      _sttReady = await _stt.initialize(
        onStatus: (s) => onStatus?.call(s),
        onError: (e) => onError?.call(e),
        debugLogging: false,
      );
    } catch (_) {
      _sttReady = false;
    }
    if (_sttReady) {
      try {
        final locales = await _stt.locales();
        final pl = locales.where((l) => l.localeId.toLowerCase().startsWith('pl'));
        _localeId = pl.isNotEmpty ? pl.first.localeId : 'pl_PL';
      } catch (_) {
        _localeId = 'pl_PL';
      }
    }
    return _sttReady;
  }

  Future<void> speak(String text) async {
    await _initTts();
    try {
      await _tts.speak(text);
    } catch (_) {/* TTS failure must not block the game */}
  }

  Future<void> stopSpeaking() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }

  bool get isListening => _stt.isListening;

  Future<void> listen({
    required Duration listenFor,
    required void Function(SpeechRecognitionResult r) onResult,
  }) async {
    if (!await initStt()) return;
    await _stt.listen(
      onResult: onResult,
      listenOptions: SpeechListenOptions(
        localeId: _localeId,
        listenFor: listenFor,
        pauseFor: const Duration(seconds: 3),
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.confirmation,
      ),
    );
  }

  Future<void> stopListening() async {
    try {
      if (_stt.isListening) await _stt.cancel();
    } catch (_) {}
  }

  Future<void> stopAll() async {
    await stopListening();
    await stopSpeaking();
  }

  /// Makes text friendlier for TTS: drops emoji/robot markers and quotes.
  static String speakable(String s) => s
      .replaceAll('🤖', '')
      .replaceAll(RegExp(r'[«»„”“"]'), '')
      .replaceAll('…', '...')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
