// ===============================
//  file: lib/screens/voice_settings_section.dart
// ===============================
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/game_settings.dart';
import '../voice/gemini_judge.dart';
import '../voice/mic_permission.dart';
import '../voice/voice_engine.dart';

class VoiceSettingsSection extends StatefulWidget {
  const VoiceSettingsSection({super.key});

  @override
  State<VoiceSettingsSection> createState() => _VoiceSettingsSectionState();
}

class _VoiceSettingsSectionState extends State<VoiceSettingsSection> {
  static final Uri _keyUrl = Uri.parse('https://aistudio.google.com/apikey');

  final _ctl = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _status;
  bool _statusOk = false;

  @override
  void initState() {
    super.initState();
    context.read<GameSettings>().readAiToken().then((t) {
      if (mounted && t != null) setState(() => _ctl.text = t);
    });
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _show(String msg, bool ok) => setState(() {
        _status = msg;
        _statusOk = ok;
      });

  Future<void> _save() async {
    final gs = context.read<GameSettings>();
    FocusScope.of(context).unfocus();
    await gs.setAiToken(_ctl.text);
    _show(_ctl.text.trim().isEmpty ? 'Token usunięty.' : 'Token zapisany.', true);
  }

  Future<void> _test() async {
    final key = _ctl.text.trim();
    if (key.isEmpty) {
      _show('Najpierw wklej token.', false);
      return;
    }
    setState(() => _busy = true);
    final err = await GeminiJudge().testKey(key);
    if (!mounted) return;
    setState(() => _busy = false);
    if (err == null) {
      await context.read<GameSettings>().setAiToken(key);
      _show('Token działa i został zapisany.', true);
    } else {
      _show(err, false);
    }
  }

  Future<void> _remove() async {
    _ctl.clear();
    await context.read<GameSettings>().setAiToken(null);
    _show('Token usunięty, tryb głosowy wyłączony.', true);
  }

  Future<void> _toggleVoice(bool on) async {
    final gs = context.read<GameSettings>();
    if (on) {
      final ok = await ensureMicPermission(context);
      if (!ok) {
        _show('Tryb głosowy wymaga dostępu do mikrofonu.', false);
        return;
      }
    }
    await gs.setVoiceMode(on);
  }

  @override
  Widget build(BuildContext context) {
    final gs = context.watch<GameSettings>();
    final supported = VoiceEngine.platformSupported;
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 8, bottom: 4),
          child: Text('Tryb głosowy (AI)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.mic),
          title: const Text('Tryb głosowy'),
          subtitle: Text(!supported
              ? 'Dostępny tylko na Androidzie'
              : (gs.hasAiToken
                  ? 'Aplikacja czyta imię gracza i pytanie, słucha odpowiedzi i sama ją ocenia. '
                      'Czas na odpowiedź: ${gs.timeSeconds} s (ustawienie „Czas na pytanie”).'
                  : 'Najpierw wpisz i zapisz token AI poniżej.')),
          value: gs.voiceMode && supported,
          onChanged: (supported && gs.hasAiToken) ? _toggleVoice : null,
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _ctl,
          obscureText: _obscure,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: 'Token AI (klucz Gemini API)',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              tooltip: _obscure ? 'Pokaż' : 'Ukryj',
              icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(icon: const Icon(Icons.save), label: const Text('Zapisz'), onPressed: _busy ? null : _save),
          OutlinedButton.icon(
            icon: _busy
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.wifi_tethering),
            label: const Text('Testuj token'),
            onPressed: _busy ? null : _test,
          ),
          if (gs.hasAiToken)
            TextButton.icon(icon: const Icon(Icons.delete_outline), label: const Text('Usuń'), onPressed: _busy ? null : _remove),
        ]),
        if (_status != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(_status!, style: TextStyle(color: _statusOk ? Colors.green : scheme.error)),
          ),
        const SizedBox(height: 12),
        const Text('Jak zdobyć token (za darmo):', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        const Text(
          '1. Otwórz Google AI Studio i zaloguj się kontem Google.\n'
          '2. Kliknij „Create API key” (Utwórz klucz API).\n'
          '3. Skopiuj klucz, wklej go powyżej i naciśnij „Testuj token”.\n'
          'Klucz jest darmowy i ma dzienne limity zapytań. Większość odpowiedzi ocenia sama '
          'aplikacja – AI jest pytane tylko, gdy nie jest pewna. Wtedy do Google trafia tylko tekst '
          'pytania i rozpoznanej odpowiedzi. Token jest zapisany w zaszyfrowanym magazynie telefonu.',
        ),
        TextButton.icon(
          icon: const Icon(Icons.open_in_new),
          label: const Text('aistudio.google.com/apikey'),
          onPressed: () => launchUrl(_keyUrl, mode: LaunchMode.externalApplication),
        ),
      ],
    );
  }
}
