// ===============================
//  file: lib/voice/gemini_judge.dart
// ===============================
//
// Asks the Gemini API (Google AI Studio key) whether a spoken answer is
// correct. Only used for answers the local matcher could not decide.

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class AiVerdict {
  final bool? correct; // null → AI unavailable, use the local verdict
  final String? note;  // short Polish note for the UI when something failed
  const AiVerdict(this.correct, [this.note]);
}

class GeminiJudge {
  /// Cheap, low-latency model. If Google retires it, the "latest" alias is
  /// tried automatically.
  static const String model = 'gemini-3.5-flash-lite';
  static const String fallbackModel = 'gemini-flash-lite-latest';
  static const Duration timeout = Duration(seconds: 6);
  static const _base = 'https://generativelanguage.googleapis.com/v1beta/models';

  final http.Client _client;
  GeminiJudge({http.Client? client}) : _client = client ?? http.Client();

  static String buildPrompt(String question, String correctAnswer, String heard) =>
      'Jesteś sędzią w polskim teleturnieju "Jeden z dziesięciu". '
      'Oceń, czy odpowiedź gracza (rozpoznana z mowy, mogą być błędy rozpoznawania, '
      'odmiana i brak polskich znaków) oznacza to samo co poprawna odpowiedź. '
      'Bądź rzetelny: uznaj synonimy, inną formę gramatyczną, samo nazwisko osoby '
      'i zapis liczby słownie; nie uznawaj odpowiedzi innej, zbyt ogólnej ani zgadywania kilku wariantów.\n'
      'Pytanie: $question\n'
      'Poprawna odpowiedź: $correctAnswer\n'
      'Odpowiedź gracza: $heard\n'
      'Odpowiedz wyłącznie JSON: {"correct": true} albo {"correct": false}.';

  Future<AiVerdict> judge({
    required String apiKey,
    required String question,
    required String correctAnswer,
    required String heard,
  }) async {
    final body = jsonEncode({
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': buildPrompt(question, correctAnswer, heard)}
          ]
        }
      ],
      'generationConfig': {
        'temperature': 0,
        'maxOutputTokens': 200,
        'responseMimeType': 'application/json',
        'responseSchema': {
          'type': 'OBJECT',
          'properties': {
            'correct': {'type': 'BOOLEAN'}
          },
          'required': ['correct'],
        },
      },
    });

    try {
      var res = await _post(model, apiKey, body);
      if (res.statusCode == 404) res = await _post(fallbackModel, apiKey, body);
      if (res.statusCode == 429) {
        return const AiVerdict(null, 'Limit AI wyczerpany – oceniono lokalnie');
      }
      if (res.statusCode == 400 || res.statusCode == 401 || res.statusCode == 403) {
        return const AiVerdict(null, 'Token AI odrzucony – sprawdź go w ustawieniach');
      }
      if (res.statusCode != 200) {
        return AiVerdict(null, 'Błąd AI (${res.statusCode}) – oceniono lokalnie');
      }
      final v = parseResponse(res.body);
      if (v == null) return const AiVerdict(null, 'Niezrozumiała odpowiedź AI – oceniono lokalnie');
      return AiVerdict(v);
    } on TimeoutException {
      return const AiVerdict(null, 'AI nie odpowiedziało na czas – oceniono lokalnie');
    } catch (_) {
      return const AiVerdict(null, 'Brak połączenia z AI – oceniono lokalnie');
    }
  }

  Future<http.Response> _post(String m, String key, String body) => _client
      .post(
        Uri.parse('$_base/$m:generateContent'),
        headers: {'Content-Type': 'application/json', 'x-goog-api-key': key},
        body: body,
      )
      .timeout(timeout);

  /// Extracts `correct` from a generateContent response body.
  static bool? parseResponse(String responseBody) {
    try {
      final j = jsonDecode(responseBody) as Map<String, dynamic>;
      final parts = (j['candidates'] as List?)?.first?['content']?['parts'] as List?;
      if (parts == null) return null;
      final text = parts
          .where((p) => p is Map && p['thought'] != true && p['text'] is String)
          .map((p) => p['text'] as String)
          .join();
      final m = RegExp(r'\{[^{}]*\}').firstMatch(text);
      if (m != null) {
        final inner = jsonDecode(m.group(0)!);
        if (inner is Map && inner['correct'] is bool) return inner['correct'] as bool;
      }
      final low = text.toLowerCase();
      if (low.contains('true')) return true;
      if (low.contains('false')) return false;
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Checks whether the key works. Returns null when OK, otherwise a Polish
  /// error message.
  Future<String?> testKey(String apiKey) async {
    try {
      var res = await _client
          .get(Uri.parse('$_base/$model'), headers: {'x-goog-api-key': apiKey})
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 404) {
        res = await _client
            .get(Uri.parse('$_base/$fallbackModel'), headers: {'x-goog-api-key': apiKey})
            .timeout(const Duration(seconds: 8));
      }
      switch (res.statusCode) {
        case 200:
          return null;
        case 429:
          return 'Token działa, ale dzienny limit jest chwilowo wyczerpany.';
        case 400:
        case 401:
        case 403:
          return 'Token jest nieprawidłowy albo nieaktywny.';
        default:
          return 'Nieoczekiwana odpowiedź serwera (${res.statusCode}).';
      }
    } on TimeoutException {
      return 'Serwer nie odpowiedział na czas.';
    } catch (_) {
      return 'Brak połączenia z internetem.';
    }
  }
}
