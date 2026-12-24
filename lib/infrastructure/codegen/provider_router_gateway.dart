import '../../application/ai/ai_gateway.dart';
import '../../application/office/approval_store.dart';
import '../../application/office/office_hub.dart';
import '../../application/office/provider_store.dart';
import '../../core/result/ares_result.dart';
import '../../core/security/cost_policy.dart';
import '../../domain/ai/ai_request.dart';
import '../../domain/ai/ai_response.dart';
import '../../domain/office/ai_provider.dart';
import '../ai/local_model_service.dart';
import '../ai/local_prompt_builder.dart';
import 'embedded_local_ai_gateway_adapter.dart';
import 'free_remote_ai_gateway_adapter.dart';
import 'local_ai_gateway_adapter.dart';
import 'openai_compatible_transport.dart';

/// Etkin yapay zekâları Model Sıralaması'na göre dener.
///
/// - Kotası dolan sağlayıcı atlanır ve sıradaki sağlayıcı denenir.
/// - Ücretli sağlayıcı kullanıcı onayı olmadan çağrılmaz.
/// - ares_embedded_local kimliği gömülü llama.cpp motorunu kullanır.
class ProviderRouterGateway implements AresAiGateway {
  ProviderRouterGateway({
    required this.providers,
    required this.approvals,
    this.hub,
    this.transport,
    LocalModelService? localModelService,
  }) : _localModelService = localModelService;

  static const String embeddedLocalProviderId = 'ares_embedded_local';

  final ProviderStore providers;
  final ApprovalStore approvals;
  final OfficeHub? hub;

  /// Testlerde sahte HTTP vermek için.
  final AiHttpTransport? transport;

  /// Gömülü yerel motor servisi.
  final LocalModelService? _localModelService;

  /// Son başarılı cevabı veren sağlayıcının adı.
  String lastProviderName = '';

  static const String noProviderMessage =
      'CEO ve ekip için kullanılabilir yapay zekâ yok. Ayarlar > API Anahtarları (veya AI Kataloğu) bölümünden '
      'bir sağlayıcıyı etkinleştirip adres, model ve API anahtarını girin. '
      'Yerel model yalnızca komutları anlayıp CEO\'ya iletir; işi CEO ve ekip yapay zekâları yapar.';

  /// CEO, ekipler, kod ve içerik üretimi: gömülü yerel model KULLANILMAZ.
  @override
  Future<AresResult<AiResponse>> generate(AiRequest request) =>
      generateFor(request, excludeEmbedded: true);

  /// Dinleyici'nin komutu anlaması için gömülü yerel modeli çağırır.
  /// Yerel model kapalıysa veya hazır değilse hata döner (komut o zaman olduğu gibi iletilir).
  Future<AresResult<AiResponse>> askListener(String instruction) async {
    final embedded = providers.byId(embeddedLocalProviderId);
    if (embedded == null || !embedded.enabled || embedded.deprecated) {
      return const AresFailure<AiResponse>('Yerel dinleyici modeli kapalı.');
    }
    final service = _localModelService;
    if (service == null) {
      return const AresFailure<AiResponse>('Yerel dinleyici modeli bağlı değil.');
    }
    final adapter = EmbeddedLocalAiGatewayAdapter(
      service: service,
      maxTokens: 96,
      temperature: 0.1,
      system: LocalPromptBuilder.listenerSystemText,
    );
    return adapter.generate(
      AiRequest(instruction: instruction, costClass: AiCostClass.local),
    );
  }

  /// [preferredId] verilirse önce o sağlayıcı denenir.
  /// [excludeEmbedded]: gömülü yerel model aday listesinden çıkarılır.
  /// [embeddedOnly]: yalnızca gömülü yerel model denenir.
  Future<AresResult<AiResponse>> generateFor(
    AiRequest request, {
    String? preferredId,
    bool excludeEmbedded = false,
    bool embeddedOnly = false,
  }) async {
    final candidates = <AiProviderConfig>[...providers.callable];
    if (excludeEmbedded) {
      candidates.removeWhere((p) => p.id == embeddedLocalProviderId);
    }
    if (embeddedOnly) {
      candidates.removeWhere((p) => p.id != embeddedLocalProviderId);
    }

    if (preferredId != null) {
      final index = candidates.indexWhere((p) => p.id == preferredId);
      if (index > 0) {
        final preferred = candidates.removeAt(index);
        candidates.insert(0, preferred);
      }
    }

    if (candidates.isEmpty) {
      return const AresFailure<AiResponse>(noProviderMessage);
    }

    final notes = <String>[];
    final cooledDown = <AiProviderConfig>[];
    final stats = _PassStats();

    final first = await _tryCandidates(
      candidates,
      request,
      notes,
      cooledDown,
      stats,
      ignoreCooldown: false,
    );
    if (first != null) return first;

    // Hiçbir sağlayıcı denenmediyse (hepsi kısa bekleme süresindeyse) kullanıcı şimdi
    // istediği için bekleme süresi yok sayılıp bir kez daha denenir.
    if (stats.attempted == 0 && cooledDown.isNotEmpty) {
      final second = await _tryCandidates(
        cooledDown,
        request,
        notes,
        <AiProviderConfig>[],
        stats,
        ignoreCooldown: true,
      );
      if (second != null) return second;
    }

    return AresFailure<AiResponse>(
      'Hiçbir yapay zekâ cevap veremedi:\n- ${notes.join('\n- ')}',
    );
  }

  /// Sağlayıcının kota/hız sınırı bildirdikten sonra yeniden deneneceği zaman.
  /// Bellekte tutulur; uygulama yeniden açılınca sağlayıcı hemen yeniden denenir.
  final Map<String, DateTime> _retryAfter = <String, DateTime>{};

  Future<AresResult<AiResponse>?> _tryCandidates(
    List<AiProviderConfig> list,
    AiRequest request,
    List<String> notes,
    List<AiProviderConfig> cooledDown,
    _PassStats stats, {
    required bool ignoreCooldown,
  }) async {
    for (final p in list) {
      final today = providers.today;

      // Kullanıcının kendi koyduğu günlük sınır kesindir.
      final userCapReached =
          p.dailyLimit > 0 && p.usageDay == today && p.usedToday >= p.dailyLimit;
      if (userCapReached) {
        notes.add('${p.name}: sizin belirlediğiniz günlük sınıra ulaşıldı.');
        continue;
      }

      // Sağlayıcının bildirdiği kota/hız sınırı: kısa süre beklenir, sonra yeniden denenir.
      // Eskiden bu işaret bütün gün sağlayıcıyı kapatıyordu; geçici 429 bile günü bitiriyordu.
      final signaled = p.limitDay == today;
      if (signaled && !ignoreCooldown) {
        final until = _retryAfter[p.id];
        if (until != null && DateTime.now().isBefore(until)) {
          final minutes = until.difference(DateTime.now()).inMinutes + 1;
          notes.add('${p.name}: kota/hız sınırı bildirdi; yaklaşık $minutes dk sonra yeniden denenecek.');
          cooledDown.add(p);
          continue;
        }
      }

      if (!p.configured) {
        notes.add(
          '${p.name}: ${p.model.trim().isEmpty && p.hasKey ? 'model adı boş (Ayarlar > AI Kataloğu > Modelleri getir)' : 'adres, model veya API anahtarı eksik'}.',
        );
        continue;
      }

      if (p.category == ProviderCategory.paid && !p.paidApproved) {
        final created = await approvals.request(
          kind: 'paid_ai',
          title: 'Ücretli AI kullanım onayı: ${p.name}',
          detail:
              '${p.name} ücretlidir. Onaylarsanız istekler bu servise gönderilir ve hesabınızdan ücret kesilebilir.',
          refId: p.id,
        );

        if (created) {
          hub?.notify(
            'Ücretli AI kullanımı için onay bekliyor: ${p.name}',
            level: 'warn',
          );
        }

        notes.add('${p.name}: ücretli, kullanıcı onayı bekleniyor.');
        continue;
      }

      stats.attempted += 1;
      final AresAiGateway adapter = _adapterFor(p);

      final result = await adapter.generate(
        AiRequest(
          instruction: request.instruction,
          costClass: _costClassOf(p),
        ),
      );

      if (result is AresSuccess<AiResponse>) {
        lastProviderName = p.name;
        _retryAfter.remove(p.id);
        if (signaled) await providers.clearLimitFlag(p.id);
        await providers.recordUse(p.id);
        return result;
      }

      if (result is AresFailure<AiResponse>) {
        notes.add('${p.name}: ${result.message}');

        if (_isQuotaError(result.message)) {
          final firstTime = p.limitDay != today;
          await providers.markLimit(p.id);
          _retryAfter[p.id] = DateTime.now().add(
            _isDailyQuota(result.message)
                ? const Duration(minutes: 30)
                : const Duration(minutes: 2),
          );
          if (firstTime) {
            hub?.notify(
              '${p.name} kota/hız sınırı bildirdi; iş sıradaki yapay zekâya devredildi, sağlayıcı kısa süre sonra yeniden denenecek.',
              level: 'warn',
            );
          }
        }
      }
    }
    return null;
  }

  bool _isDailyQuota(String message) {
    final m = message.toLowerCase();
    return m.contains('per day') ||
        m.contains('perday') ||
        m.contains('daily') ||
        m.contains('günlük') ||
        m.contains('insufficient_quota') ||
        m.contains('exceeded your current quota');
  }

  /// Tek bir sağlayıcıyı yedekleme ve sıralama olmadan dener.
  /// Kullanım sayacına işlenmez; ücretli sağlayıcı onaysız çağrılmaz.
  Future<AresResult<AiResponse>> testProvider(
    AiProviderConfig p,
  ) async {
    if (!p.chat) {
      return const AresFailure<AiResponse>(
        'Bu sağlayıcı sohbet için kullanılamaz (araç AI).',
      );
    }

    if (!p.configured) {
      return AresFailure<AiResponse>(
        '${p.name}: adres, model veya API anahtarı eksik.',
      );
    }

    if (p.category == ProviderCategory.paid && !p.paidApproved) {
      return AresFailure<AiResponse>(
        '${p.name} ücretli; test için önce Ayarlar > Onaylar bölümünden onay verin.',
      );
    }

    final AresAiGateway adapter = _adapterFor(p);

    return adapter.generate(
      const AiRequest(
        instruction: 'Sadece "tamam" yaz.',
        costClass: AiCostClass.free,
      ),
    );
  }

  AresAiGateway _adapterFor(AiProviderConfig p) {
    if (p.category == ProviderCategory.local) {
      if (p.id == embeddedLocalProviderId) {
        final service = _localModelService;

        if (service == null) {
          return _UnavailableEmbeddedLocalGateway();
        }

        return EmbeddedLocalAiGatewayAdapter(service: service);
      }

      // Diğer yerel sağlayıcılar Ollama/LM Studio HTTP adaptörünü kullanır.
      return LocalAiGatewayAdapter(
        baseUrl: p.baseUrl,
        model: p.model,
        transport: transport,
      );
    }

    return FreeRemoteAiGatewayAdapter(
      baseUrl: p.baseUrl,
      model: p.model,
      apiKey: p.hasKey ? p.apiKey : null,
      transport: transport,
    );
  }

  AiCostClass _costClassOf(AiProviderConfig p) {
    switch (p.category) {
      case ProviderCategory.local:
        return AiCostClass.local;
      case ProviderCategory.free:
        return AiCostClass.free;
      case ProviderCategory.paid:
        return AiCostClass.paid;
      case ProviderCategory.limitedFree:
      case ProviderCategory.tool:
      case ProviderCategory.other:
        return AiCostClass.limitedFree;
    }
  }

  bool _isQuotaError(String message) {
    final m = message.toLowerCase();

    return m.contains('http 429') ||
        m.contains('http 402') ||
        m.contains('quota') ||
        m.contains('rate limit') ||
        m.contains('too many requests') ||
        m.contains('kota');
  }
}

/// Servis henüz ana yönetime bağlanmamışsa güvenli hata döndürür.
class _UnavailableEmbeddedLocalGateway implements AresAiGateway {
  @override
  Future<AresResult<AiResponse>> generate(AiRequest request) async {
    return const AresFailure<AiResponse>(
      'Gömülü yerel AI servisi ana yönetime bağlanmamış. '
      'Model yükleme bağlantısı tamamlanmalıdır.',
    );
  }
}

/// Bir deneme turunda kaç sağlayıcıya gerçekten istek gönderildiğini sayar.
class _PassStats {
  int attempted = 0;
}
