// ===============================
//  file: lib/voice/mic_permission.dart
// ===============================
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

/// Asks for RECORD_AUDIO with a Polish explanation first. Returns true when
/// the microphone may be used.
Future<bool> ensureMicPermission(BuildContext context) async {
  var status = await Permission.microphone.status;
  if (status.isGranted) return true;
  if (!context.mounted) return false;

  if (status.isPermanentlyDenied) {
    final open = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mikrofon jest zablokowany'),
        content: const Text(
            'Tryb głosowy potrzebuje mikrofonu, żeby usłyszeć odpowiedź gracza. '
            'Uprawnienie zostało wcześniej odrzucone – możesz je włączyć w ustawieniach '
            'systemu: Uprawnienia → Mikrofon.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Anuluj')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Otwórz ustawienia')),
        ],
      ),
    );
    if (open == true) await openAppSettings();
    return false;
  }

  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Dostęp do mikrofonu'),
      content: const Text(
          'W trybie głosowym aplikacja czyta pytanie, a potem słucha odpowiedzi gracza '
          'przez mikrofon. Mowa jest zamieniana na tekst przez systemowe rozpoznawanie mowy '
          'Androida (zwykle usługa Google). '
          'Tylko gdy aplikacja nie jest pewna oceny, sam tekst odpowiedzi (bez nagrania) '
          'jest wysyłany do Google Gemini. Nagrania nie są zapisywane.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Nie teraz')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Dalej')),
      ],
    ),
  );
  if (go != true) return false;
  status = await Permission.microphone.request();
  return status.isGranted;
}
