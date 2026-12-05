import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class GameSettings extends ChangeNotifier {
  bool soundEnabled;
  int defaultLives;
  bool useTimer;
  int timeSeconds;
  int recencyWindow;
  bool autoFail;
  bool keepPlayers;
  bool savePlayers;

  /// Voice mode (TTS reads the question, STT listens for the answer).
  /// Can only be on while an AI token is stored.
  bool voiceMode;

  /// Whether a Gemini API key is stored in secure storage.
  bool hasAiToken;

  final SharedPreferences _prefs;

  static const _aiTokenKey = 'gemini_api_key';
  static const FlutterSecureStorage _secure = FlutterSecureStorage();

  GameSettings._(
    this._prefs,{
      required this.soundEnabled,
      required this.defaultLives,
      required this.useTimer,
      required this.timeSeconds,
      required this.recencyWindow,
      required this.autoFail,
      required this.keepPlayers,
      required this.savePlayers,
      this.voiceMode = false,
      this.hasAiToken = false,
  });

  static Future<GameSettings> load() async {
    final p = await SharedPreferences.getInstance();
    String? token;
    try {
      token = await _secure.read(key: _aiTokenKey);
    } catch (_) {
      token = null; // keystore problems → behave as if no token is stored
    }
    final hasToken = token != null && token.trim().isNotEmpty;
    return GameSettings._(
      p,
      soundEnabled   : p.getBool ('sound')         ?? true,
      defaultLives   : p.getInt  ('defaultLives')  ?? 3,
      useTimer       : p.getBool ('useTimer')      ?? true,
      timeSeconds    : p.getInt  ('timeSeconds')   ?? 15,
      recencyWindow  : p.getInt  ('recencyWindow') ?? 10,
      autoFail       : p.getBool ('autoFail')      ?? false,
      keepPlayers    : p.getBool ('keepPlayers')   ?? false,
      savePlayers    : p.getBool ('savePlayers')   ?? false,
      voiceMode      : hasToken && (p.getBool('voiceMode') ?? false),
      hasAiToken     : hasToken,
    );
  }

  // ─────────────────────────── voice mode / AI token ───────────────────────
  Future<String?> readAiToken() async {
    try {
      final t = await _secure.read(key: _aiTokenKey);
      return (t == null || t.trim().isEmpty) ? null : t.trim();
    } catch (_) {
      return null;
    }
  }

  /// Stores (or with an empty value removes) the AI token. Removing the token
  /// also switches voice mode off.
  Future<void> setAiToken(String? token) async {
    final t = token?.trim() ?? '';
    if (t.isEmpty) {
      await _secure.delete(key: _aiTokenKey);
      hasAiToken = false;
      if (voiceMode) {
        voiceMode = false;
        await _prefs.setBool('voiceMode', false);
      }
    } else {
      await _secure.write(key: _aiTokenKey, value: t);
      hasAiToken = true;
    }
    notifyListeners();
  }

  Future<void> setVoiceMode(bool on) async {
    voiceMode = on && hasAiToken;
    await _prefs.setBool('voiceMode', voiceMode);
    notifyListeners();
  }
  Future<void> toggleSound() async {
    soundEnabled = !soundEnabled;
    await _prefs.setBool('sound', soundEnabled);
    notifyListeners();
  }

  Future<void> setDefaultLives(int v) async {
    defaultLives = v.clamp(1, 99);
    await _prefs.setInt('defaultLives', defaultLives);
    notifyListeners();
  }

  Future<void> toggleTimer() async {
    useTimer = !useTimer;
    await _prefs.setBool('useTimer', useTimer);
    notifyListeners();
  }

  Future<void> setTimeSeconds(int v) async {
    timeSeconds = v.clamp(5, 120);
    await _prefs.setInt('timeSeconds', timeSeconds);
    notifyListeners();
  }

  Future<void> setRecencyWindow(int v) async {
    recencyWindow = v.clamp(10, 1000);
    await _prefs.setInt('recencyWindow', recencyWindow);
    notifyListeners();
  }

  Future<void> toggleAutoFail() async {
    autoFail = !autoFail;
    await _prefs.setBool('autoFail', autoFail);
    notifyListeners();
  }

  Future<void> toggleKeepPlayers() async {
    keepPlayers = !keepPlayers;
    await _prefs.setBool('keepPlayers', keepPlayers);
    notifyListeners();
  }

  Future<void> toggleSavePlayers() async {
    savePlayers = !savePlayers;
    await _prefs.setBool('savePlayers', savePlayers);
    notifyListeners();
  }
}
