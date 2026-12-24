import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/result/ares_result.dart';
import '../../../lib/core/security/cost_policy.dart';
import '../../../lib/domain/ai/ai_request.dart';
import '../../../lib/domain/ai/ai_response.dart';
import '../../../lib/infrastructure/codegen/free_remote_ai_gateway_adapter.dart';
import '../../../lib/infrastructure/codegen/openai_compatible_transport.dart';

void main() {
  test('temperature reddeden model için istek onsuz yeniden gönderilir', () async {
    final bodies = <Map<String, Object?>>[];
    final adapter = FreeRemoteAiGatewayAdapter(
      baseUrl: 'https://example.com/v1',
      model: 'm',
      apiKey: 'k',
      transport: _Transport((body) {
        bodies.add(body);
        if (body.containsKey('temperature')) {
          return const AiHttpResponse(
            statusCode: 400,
            body: '{"error":{"message":"Unsupported value: temperature does not support 0"}}',
          );
        }
        return const AiHttpResponse(
          statusCode: 200,
          body: '{"choices":[{"message":{"content":"merhaba"}}]}',
        );
      }),
    );

    final result = await adapter.generate(
      const AiRequest(instruction: 'selam', costClass: AiCostClass.free),
    );

    expect(result, isA<AresSuccess<AiResponse>>());
    expect(bodies.length, 2);
    expect(bodies.last.containsKey('temperature'), isFalse);
  });
}

class _Transport implements AiHttpTransport {
  _Transport(this.onPost);

  final AiHttpResponse Function(Map<String, Object?> body) onPost;

  @override
  Future<AiHttpResponse> postJson({
    required Uri uri,
    required Map<String, String> headers,
    required Map<String, Object?> body,
    Duration timeout = const Duration(seconds: 90),
  }) async =>
      onPost(body);

  @override
  Future<AiHttpResponse> getJson({
    required Uri uri,
    required Map<String, String> headers,
    Duration timeout = const Duration(seconds: 30),
  }) async =>
      throw UnimplementedError();
}
