import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jeden_z_dziesieciu/voice/gemini_judge.dart';

String _resp(String text) => jsonEncode({
      'candidates': [
        {
          'content': {
            'parts': [
              {'text': text}
            ]
          }
        }
      ]
    });

void main() {
  test('parsuje odpowiedź JSON', () {
    expect(GeminiJudge.parseResponse(_resp('{"correct": true}')), isTrue);
    expect(GeminiJudge.parseResponse(_resp('```json\n{"correct":false}\n```')), isFalse);
    expect(GeminiJudge.parseResponse('nie json'), isNull);
  });

  test('wysyła klucz w nagłówku i krótki prompt', () async {
    late http.Request sent;
    final judge = GeminiJudge(client: MockClient((req) async {
      sent = req;
      return http.Response(_resp('{"correct": true}'), 200);
    }));
    final v = await judge.judge(apiKey: 'K', question: 'Q?', correctAnswer: 'A', heard: 'a');
    expect(v.correct, isTrue);
    expect(sent.headers['x-goog-api-key'], 'K');
    expect(sent.url.path, contains(GeminiJudge.model));
    expect(sent.body, contains('Poprawna odpowiedź: A'));
  });

  test('429 → brak werdyktu AI i polska notka', () async {
    final judge = GeminiJudge(client: MockClient((_) async => http.Response('{}', 429)));
    final v = await judge.judge(apiKey: 'K', question: 'Q', correctAnswer: 'A', heard: 'B');
    expect(v.correct, isNull);
    expect(v.note, contains('Limit'));
  });

  test('404 → próbuje modelu zapasowego', () async {
    final paths = <String>[];
    final judge = GeminiJudge(client: MockClient((req) async {
      paths.add(req.url.path);
      return req.url.path.contains(GeminiJudge.model)
          ? http.Response('{}', 404)
          : http.Response(_resp('{"correct": false}'), 200);
    }));
    final v = await judge.judge(apiKey: 'K', question: 'Q', correctAnswer: 'A', heard: 'B');
    expect(v.correct, isFalse);
    expect(paths.last, contains(GeminiJudge.fallbackModel));
  });

  test('błąd sieci → brak werdyktu AI', () async {
    final judge = GeminiJudge(client: MockClient((_) async => throw http.ClientException('x')));
    final v = await judge.judge(apiKey: 'K', question: 'Q', correctAnswer: 'A', heard: 'B');
    expect(v.correct, isNull);
    expect(v.note, isNotNull);
  });
}
