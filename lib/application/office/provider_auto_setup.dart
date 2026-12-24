import '../../domain/office/ai_provider.dart';
import '../../infrastructure/codegen/openai_compatible_transport.dart';
import 'default_model_picker.dart';
import 'provider_store.dart';

/// Bir sağlayıcı için otomatik hazırlama sonucu.
class AutoSetupResult {
  const AutoSetupResult(this.provider, this.note, {this.changed = false});

  final AiProviderConfig provider;

  /// Kullanıcıya gösterilebilecek kısa açıklama (boş olabilir).
  final String note;
  final bool changed;
}

/// API anahtarı girilmiş ama modeli boş olan ücretsiz sağlayıcılara, sağlayıcının
/// kendi model listesinden bir model seçer ve sağlayıcıyı etkinleştirir.
///
/// Neden: Katalogdaki Groq, OpenRouter, Gemini, Mistral gibi sağlayıcıların model alanı
/// boş gelir; model boşken sağlayıcı "yapılandırılmamış" sayılır, otomatik etkinleşmez ve
/// CEO ona hiç istek göndermez. Ücretli sağlayıcılara dokunulmaz.
class ProviderAutoSetup {
  ProviderAutoSetup({RemoteModelCatalog? catalog})
      : _catalog = catalog ?? RemoteModelCatalog();

  final RemoteModelCatalog _catalog;

  static bool eligible(AiProviderConfig p) {
    if (!p.chat || p.deprecated || !p.hasKey) return false;
    if (p.baseUrl.trim().isEmpty || p.model.trim().isNotEmpty) return false;
    if (p.category == ProviderCategory.local ||
        p.category == ProviderCategory.paid ||
        p.category == ProviderCategory.tool) {
      return false;
    }
    return p.category == ProviderCategory.free ||
        p.category == ProviderCategory.limitedFree ||
        p.id == 'huggingface';
  }

  /// Tek sağlayıcıyı hazırlar; kaydetmez.
  Future<AutoSetupResult> prepareOne(AiProviderConfig p) async {
    if (!eligible(p)) return AutoSetupResult(p, '');
    try {
      final ids = await _catalog.listModels(baseUrl: p.baseUrl, apiKey: p.apiKey);
      final picked = pickDefaultModel(ids);
      if (picked == null) {
        return AutoSetupResult(
          p,
          '${p.name}: model listesinden uygun bir model seçilemedi. AI Kataloğu > ${p.name} > "Modelleri getir" ile seçin.',
        );
      }
      return AutoSetupResult(
        p.copyWith(model: picked, enabled: true),
        '${p.name}: model otomatik seçildi ($picked) ve etkinleştirildi.',
        changed: true,
      );
    } catch (error) {
      return AutoSetupResult(
        p,
        '${p.name}: model listesi alınamadı ($error). AI Kataloğu bölümünden model adını elle girin.',
      );
    }
  }

  /// Kayıtlı tüm uygun sağlayıcıları hazırlar ve kaydeder. Notları döndürür.
  Future<List<String>> run(ProviderStore store) async {
    final notes = <String>[];
    for (final p in List<AiProviderConfig>.of(store.ordered)) {
      if (!eligible(p)) continue;
      final result = await prepareOne(p);
      if (result.changed) {
        // Araya giren kullanıcı değişikliklerini ezmemek için güncel kayıt kontrol edilir.
        final current = store.byId(p.id);
        if (current != null && current.model.trim().isEmpty) {
          await store.upsert(current.copyWith(model: result.provider.model, enabled: true));
        }
      }
      if (result.note.isNotEmpty) notes.add(result.note);
    }
    return notes;
  }
}
