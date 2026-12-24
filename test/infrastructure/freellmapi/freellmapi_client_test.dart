import 'package:flutter_test/flutter_test.dart';

import '../../../lib/application/office/provider_catalog_seed.dart';
import '../../../lib/infrastructure/codegen/openai_compatible_transport.dart';
import '../../../lib/infrastructure/freellmapi/freellmapi_client.dart';

void main() {
  test('normalizeBase adresi /v1 köküne çevirir', () {
    expect(FreeLlmApiClient.normalizeBase('http://127.0.0.1:3001'), 'http://127.0.0.1:3001/v1');
    expect(FreeLlmApiClient.normalizeBase('http://a:3001/v1/'), 'http://a:3001/v1');
    expect(FreeLlmApiClient.normalizeBase('http://a:3001/v1/chat/completions'), 'http://a:3001/v1');
    expect(FreeLlmApiClient.normalizeBase('  '), '');
  });

  test('check: modelleri ve aylık kullanımı okur, anahtarı header olarak yollar', () async {
    final seen = <String>[];
    final client = FreeLlmApiClient(
      transport: _FakeTransport((uri, headers) async {
        seen.add(uri.path);
        expect(headers['Authorization'], 'Bearer freellmapi-test');
        if (uri.path.endsWith('/models')) {
          return const AiHttpResponse(
            statusCode: 200,
            body: '{"data":[{"id":"auto"},{"id":"gemini-2.5-flash"}]}',
          );
        }
        return const AiHttpResponse(
          statusCode: 200,
          body: '{"month":"2026-12","requests":5,"tokens":1200}',
        );
      }),
    );

    final status = await client.check(baseUrl: 'http://127.0.0.1:3001', apiKey: 'freellmapi-test');

    expect(status.reachable, isTrue);
    expect(status.models, <String>['auto', 'gemini-2.5-flash']);
    expect(status.requests, 5);
    expect(status.tokens, 1200);
    expect(seen, <String>['/v1/models', '/v1/usage']);
  });

  test('check: yanlış anahtarda 401 anlaşılır hata verir', () async {
    final client = FreeLlmApiClient(
      transport: _FakeTransport((uri, headers) async => const AiHttpResponse(statusCode: 401, body: '{}')),
    );
    final status = await client.check(baseUrl: 'http://x/v1', apiKey: 'yanlis');
    expect(status.reachable, isFalse);
    expect(status.message, contains('anahtarı kabul etmedi'));
  });

  test('check: sunucu kapalıysa ulaşılamadı der', () async {
    final client = FreeLlmApiClient(
      transport: _FakeTransport((uri, headers) async => throw Exception('refused')),
    );
    final status = await client.check(baseUrl: 'http://x/v1', apiKey: 'k');
    expect(status.reachable, isFalse);
    expect(status.message, contains('ulaşılamadı'));
  });

  test('seed: freellmapi sağlayıcısı sohbet için tanımlı ve varsayılan olarak kapalı', () {
    final p = seedProviders().firstWhere((x) => x.id == 'freellmapi');
    expect(p.chat, isTrue);
    expect(p.enabled, isFalse);
    expect(p.model, 'auto');
    expect(p.baseUrl, 'http://127.0.0.1:3001/v1');
  });
}

class _FakeTransport implements AiHttpTransport {
  _FakeTransport(this.onGet);

  final Future<AiHttpResponse> Function(Uri uri, Map<String, String> headers) onGet;

  @override
  Future<AiHttpResponse> getJson({
    required Uri uri,
    required Map<String, String> headers,
    Duration timeout = const Duration(seconds: 30),
  }) =>
      onGet(uri, headers);

  @override
  Future<AiHttpResponse> postJson({
    required Uri uri,
    required Map<String, String> headers,
    required Map<String, Object?> body,
    Duration timeout = const Duration(seconds: 90),
  }) async =>
      throw UnimplementedError();
}
