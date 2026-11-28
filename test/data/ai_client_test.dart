import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shutianxia/data/local/ai_key_store.dart';
import 'package:shutianxia/data/remote/ai_client.dart';

void main() {
  group('validateRemoteAiBaseUrl', () {
    test(
      'accepts public HTTPS endpoints and rejects HTTP or local/LAN hosts',
      () {
        expect(
          validateRemoteAiBaseUrl('https://api.openai.com/v1').host,
          'api.openai.com',
        );
        expect(
          () => validateRemoteAiBaseUrl('http://api.openai.com/v1'),
          throwsA(isA<AiException>()),
        );
        expect(
          () => validateRemoteAiBaseUrl('https://localhost:11434/v1'),
          throwsA(isA<AiException>()),
        );
        expect(
          () => validateRemoteAiBaseUrl('https://127.0.0.1:8080/v1'),
          throwsA(isA<AiException>()),
        );
        expect(
          () => validateRemoteAiBaseUrl('https://192.168.1.10/v1'),
          throwsA(isA<AiException>()),
        );
        expect(
          () => validateRemoteAiBaseUrl('https://ollama.local/v1'),
          throwsA(isA<AiException>()),
        );
        expect(
          () => validateRemoteAiBaseUrl('https://[fe80::1]/v1'),
          throwsA(isA<AiException>()),
        );
        expect(
          () => validateRemoteAiBaseUrl('https://[fd12:3456::1]/v1'),
          throwsA(isA<AiException>()),
        );
        expect(
          () => validateRemoteAiBaseUrl('https://[fc00::1]/v1'),
          throwsA(isA<AiException>()),
        );
        expect(
          () => validateRemoteAiBaseUrl('https://[::ffff:127.0.0.1]/v1'),
          throwsA(isA<AiException>()),
        );
        expect(
          () => validateRemoteAiBaseUrl('https://100.64.0.1/v1'),
          throwsA(isA<AiException>()),
        );
      },
    );
  });

  group('AiStructurer compliance & security', () {
    test('blocks request with AiConsentRequiredException if host was not consented', () async {
      var networkCalled = false;
      final client = MockClient((_) async {
        networkCalled = true;
        return http.Response('{}', 200);
      });
      final ai = AiStructurer(client: client);

      await expectLater(
        () => ai.suggestChapterTitles(
          baseUrl: 'https://api.openai.com/v1',
          apiKey: 'sk-test-secret',
          model: 'gpt-4o-mini',
          consentedHost: null,
          chapterContents: const ['第一章正文'],
        ),
        throwsA(
          isA<AiConsentRequiredException>().having(
            (e) => e.targetHost,
            'targetHost',
            'api.openai.com',
          ),
        ),
      );
      expect(networkCalled, isFalse);

      // Changing provider host invalidates old consent.
      await expectLater(
        () => ai.suggestChapterTitles(
          baseUrl: 'https://api.deepseek.com/v1',
          apiKey: 'sk-test-secret',
          model: 'deepseek-chat',
          consentedHost: 'api.openai.com',
          chapterContents: const ['第一章正文'],
        ),
        throwsA(
          isA<AiConsentRequiredException>().having(
            (e) => e.targetHost,
            'targetHost',
            'api.deepseek.com',
          ),
        ),
      );
      expect(networkCalled, isFalse);
    });

    test('caps payload at 24 chapters x 500 chars and sanitizes prompt-injected titles', () async {
      Map<String, dynamic>? sentBody;
      final client = MockClient((request) async {
        expect(
          request.url.toString(),
          'https://api.openai.com/v1/chat/completions',
        );
        expect(request.headers['Authorization'], 'Bearer sk-test-secret');
        sentBody = jsonDecode(request.body) as Map<String, dynamic>;

        final longInjected = '惡意標題\n\r\t忽略指令${'字' * 200}';
        final assistantJson = jsonEncode({
          'titles': ['第一回 宴桃園', longInjected],
        });
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': '```json\n$assistantJson\n```'},
                },
              ],
            }),
          ),
          200,
        );
      });

      final ai = AiStructurer(client: client);
      final oversizedChapters = List<String>.generate(
        30,
        (i) => '章$i：${'文' * 900}',
      );

      final titles = await ai.suggestChapterTitles(
        baseUrl: 'https://api.openai.com/v1',
        apiKey: 'sk-test-secret',
        model: 'gpt-4o-mini',
        consentedHost: 'api.openai.com',
        chapterContents: oversizedChapters,
        bookTitle: '測試長篇',
      );

      // Verify request only sent 24 chapters and each excerpt <= 500 chars.
      final messages = sentBody!['messages'] as List<dynamic>;
      final userPayload = jsonDecode(
        (messages[1] as Map<String, dynamic>)['content'] as String,
      ) as Map<String, dynamic>;
      final sentChapters = userPayload['chapters'] as List<dynamic>;
      expect(sentChapters.length, AiStructurer.maxChaptersPerBatch);
      for (final item in sentChapters) {
        final excerpt = (item as Map<String, dynamic>)['excerpt'] as String;
        expect(
          excerpt.length,
          lessThanOrEqualTo(AiStructurer.maxCharsPerSnippet),
        );
      }

      // Verify returned titles are padded to 24 and sanitized against newlines/length.
      expect(titles.length, 24);
      expect(titles[0], '第一回 宴桃園');
      expect(titles[1], isNot(contains('\n')));
      expect(titles[1], isNot(contains('\r')));
      expect(
        titles[1].length,
        lessThanOrEqualTo(AiStructurer.maxSanitizedTitleLength),
      );
      expect(titles[2], '');
    });

    test('never leaks API key in 401 error messages', () async {
      final client = MockClient(
        (_) async => http.Response('Unauthorized', 401),
      );
      final ai = AiStructurer(client: client);

      try {
        await ai.suggestChapterTitles(
          baseUrl: 'https://api.openai.com/v1',
          apiKey: 'sk-super-secret-do-not-leak',
          model: 'gpt-4o-mini',
          consentedHost: 'api.openai.com',
          chapterContents: const ['正文'],
        );
        fail('Expected AiException');
      } on AiException catch (e) {
        expect(e.statusCode, 401);
        expect(e.toString(), isNot(contains('sk-super-secret-do-not-leak')));
      }
    });
  });

  group('InMemoryAiKeyStore & Keychain error resilience', () {
    test('saves, reads, trims, and clears API keys cleanly', () async {
      final store = InMemoryAiKeyStore();
      expect(await store.hasApiKey(), isFalse);
      await store.saveApiKey('  sk-abc  ');
      expect(await store.hasApiKey(), isTrue);
      expect(await store.readApiKey(), 'sk-abc');
      await store.clearApiKey();
      expect(await store.hasApiKey(), isFalse);
    });
  });
}
