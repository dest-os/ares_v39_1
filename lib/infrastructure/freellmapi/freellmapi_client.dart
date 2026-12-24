import 'dart:convert';

import '../codegen/openai_compatible_transport.dart';

/// FreeLLMAPI (github.com/tashfeenahmed/freellmapi, MIT) yönlendirme türleri.
/// Sunucu `model` alanındaki bu değerleri kendisi çözer.
class FreeLlmApiRoute {
  const FreeLlmApiRoute(this.id, this.label);

  /// Sunucuya gönderilen model değeri.
  final String id;

  /// Ekranda görünen Türkçe ad.
  final String label;

  static const List<FreeLlmApiRoute> all = <FreeLlmApiRoute>[
    FreeLlmApiRoute('auto', 'Otomatik (sıralamanıza göre)'),
    FreeLlmApiRoute('auto:balanced', 'Dengeli'),
    FreeLlmApiRoute('auto:fast', 'En hızlı'),
    FreeLlmApiRoute('auto:smart', 'En akıllı'),
    FreeLlmApiRoute('auto:reliable', 'En güvenilir'),
    FreeLlmApiRoute('auto:cheap', 'Bütçe dostu'),
    FreeLlmApiRoute('fusion', 'Fusion (birkaç model birlikte)'),
  ];
}

/// Bağlantı denemesinin sonucu.
class FreeLlmApiStatus {
  const FreeLlmApiStatus({
    required this.reachable,
    this.message = '',
    this.models = const <String>[],
    this.month = '',
    this.requests,
    this.tokens,
    this.usageNote = '',
  });

  /// Sunucuya ulaşıldı ve anahtar kabul edildi mi.
  final bool reachable;

  /// Kullanıcıya gösterilecek açıklama (hata ya da özet).
  final String message;

  /// `/v1/models` listesi.
  final List<String> models;

  /// Kullanım ayı (ör. 2026-12), biliniyorsa.
  final String month;

  /// Bu ay yapılan istek sayısı.
  final int? requests;

  /// Bu ay harcanan token sayısı.
  final int? tokens;

  /// Kullanım bilgisi alınamadıysa nedeni.
  final String usageNote;
}

/// FreeLLMAPI sunucusuna (tablette Termux ya da bilgisayarda) bağlanıp
/// durum ve kullanım bilgisini okur. Sohbet çağrıları mevcut OpenAI uyumlu
/// adaptör üzerinden yapılır; bu sınıf yalnızca denetim içindir.
class FreeLlmApiClient {
  FreeLlmApiClient({AiHttpTransport? transport})
      : _transport = transport ?? const DartIoAiHttpTransport();

  final AiHttpTransport _transport;

  /// Kullanıcının yazdığı adresi `.../v1` köküne çevirir.
  static String normalizeBase(String raw) {
    var value = raw.trim().replaceFirst(RegExp(r'/+$'), '');
    if (value.endsWith('/chat/completions')) {
      value = value.replaceFirst(RegExp(r'/chat/completions$'), '');
    }
    if (value.endsWith('/models')) {
      value = value.replaceFirst(RegExp(r'/models$'), '');
    }
    if (value.isEmpty) return value;
    if (!value.endsWith('/v1')) value = '$value/v1';
    return value;
  }

  /// Modelleri ve (varsa) aylık kullanımı okur.
  Future<FreeLlmApiStatus> check({
    required String baseUrl,
    required String apiKey,
  }) async {
    final base = normalizeBase(baseUrl);
    if (base.isEmpty) {
      return const FreeLlmApiStatus(
        reachable: false,
        message: 'Önce sunucu adresini yazın.',
      );
    }
    final headers = <String, String>{'Accept': 'application/json'};
    final key = apiKey.trim();
    if (key.isNotEmpty) headers['Authorization'] = 'Bearer $key';

    AiHttpResponse modelsResponse;
    try {
      modelsResponse = await _transport.getJson(
        uri: Uri.parse('$base/models'),
        headers: headers,
        timeout: const Duration(seconds: 12),
      );
    } catch (error) {
      return FreeLlmApiStatus(
        reachable: false,
        message: 'Sunucuya ulaşılamadı: $error\n'
            'FreeLLMAPI sunucusunun çalıştığından ve adresin doğru olduğundan emin olun.',
      );
    }

    if (modelsResponse.statusCode == 401 || modelsResponse.statusCode == 403) {
      return FreeLlmApiStatus(
        reachable: false,
        message: 'Sunucu anahtarı kabul etmedi (HTTP ${modelsResponse.statusCode}). '
            'Sunucunun Keys sayfasındaki "unified key" değerini girin.',
      );
    }
    if (modelsResponse.statusCode < 200 || modelsResponse.statusCode >= 300) {
      return FreeLlmApiStatus(
        reachable: false,
        message: 'Model listesi alınamadı (HTTP ${modelsResponse.statusCode}).',
      );
    }

    final models = parseModelIds(modelsResponse.body);

    var month = '';
    int? requests;
    int? tokens;
    var usageNote = '';
    try {
      final usage = await _transport.getJson(
        uri: Uri.parse('$base/usage'),
        headers: headers,
        timeout: const Duration(seconds: 12),
      );
      if (usage.statusCode >= 200 && usage.statusCode < 300) {
        final decoded = jsonDecode(usage.body);
        if (decoded is Map) {
          if (decoded['month'] is String) month = decoded['month'] as String;
          if (decoded['requests'] is num) {
            requests = (decoded['requests'] as num).toInt();
          }
          if (decoded['tokens'] is num) {
            tokens = (decoded['tokens'] as num).toInt();
          }
        }
      } else {
        usageNote = 'Kullanım bilgisi alınamadı (HTTP ${usage.statusCode}).';
      }
    } catch (error) {
      usageNote = 'Kullanım bilgisi alınamadı: $error';
    }

    final summary = StringBuffer('Bağlantı tamam. ${models.length} model/yol görünüyor.');
    if (models.isEmpty) {
      summary.write(' Sunucuda henüz sağlayıcı anahtarı eklenmemiş olabilir.');
    }
    return FreeLlmApiStatus(
      reachable: true,
      message: summary.toString(),
      models: models,
      month: month,
      requests: requests,
      tokens: tokens,
      usageNote: usageNote,
    );
  }

  /// `/v1/models` cevabından model kimliklerini çıkarır.
  static List<String> parseModelIds(String body) {
    try {
      final decoded = jsonDecode(body);
      final ids = <String>[];
      if (decoded is Map && decoded['data'] is List) {
        for (final item in decoded['data'] as List) {
          if (item is Map && item['id'] is String) {
            final id = (item['id'] as String).trim();
            if (id.isNotEmpty) ids.add(id);
          }
        }
      }
      return ids;
    } catch (_) {
      return <String>[];
    }
  }
}
