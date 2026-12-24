import 'package:flutter/material.dart';

import '../../application/office/provider_store.dart';
import '../../domain/office/ai_provider.dart';
import '../../infrastructure/freellmapi/freellmapi_client.dart';

const Color _panel = Color(0xFF0A1722);
const Color _line = Color(0xFF123A57);
const Color _cyan = Color(0xFF68DEFC);

/// Ayarlar > Genel AI Ayarları içindeki FreeLLMAPI bağlantı kartı.
///
/// FreeLLMAPI, onlarca ücretsiz yapay zekâ sağlayıcısını tek bir OpenAI
/// uyumlu adreste toplayan açık kaynak (MIT) bir sunucudur. Bu kart sunucunun
/// adresini ve anahtarını kaydeder, yönlendirme türünü seçtirir, bağlantıyı
/// dener ve aylık kullanımı gösterir. Sohbet çağrıları sağlayıcı zincirinde
/// ("FreeLLMAPI" satırı) diğer yapay zekâlar gibi çalışır.
class FreeLlmApiCard extends StatefulWidget {
  const FreeLlmApiCard({super.key, required this.providers, this.client});

  final ProviderStore providers;

  /// Testlerde sahte istemci vermek için.
  final FreeLlmApiClient? client;

  @override
  State<FreeLlmApiCard> createState() => _FreeLlmApiCardState();
}

class _FreeLlmApiCardState extends State<FreeLlmApiCard> {
  static const String _providerId = 'freellmapi';

  late final TextEditingController _url;
  late final TextEditingController _key;
  late String _route;
  FreeLlmApiStatus? _status;
  bool _busy = false;
  bool _showHelp = false;

  FreeLlmApiClient get _client => widget.client ?? FreeLlmApiClient();

  @override
  void initState() {
    super.initState();
    final p = widget.providers.byId(_providerId);
    _url = TextEditingController(text: p?.baseUrl ?? 'http://127.0.0.1:3001/v1');
    _key = TextEditingController(text: p?.apiKey ?? '');
    final known = FreeLlmApiRoute.all.map((r) => r.id).toList();
    final current = p?.model ?? 'auto';
    _route = known.contains(current) ? current : 'auto';
  }

  @override
  void dispose() {
    _url.dispose();
    _key.dispose();
    super.dispose();
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _test() async {
    setState(() => _busy = true);
    final result = await _client.check(baseUrl: _url.text, apiKey: _key.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = result;
    });
  }

  Future<void> _save({required bool enable}) async {
    final base = FreeLlmApiClient.normalizeBase(_url.text);
    if (base.isEmpty) {
      _toast('Önce sunucu adresini yazın.');
      return;
    }
    if (_key.text.trim().isEmpty) {
      _toast('FreeLLMAPI "unified key" anahtarını yazın.');
      return;
    }
    final old = widget.providers.byId(_providerId);
    if (old == null) {
      _toast('FreeLLMAPI kaydı bulunamadı. Uygulamayı yeniden açın.');
      return;
    }
    await widget.providers.upsert(
      old.copyWith(
        baseUrl: base,
        apiKey: _key.text.trim(),
        model: _route,
        enabled: enable ? true : old.enabled,
        limitDay: '',
      ),
    );
    if (!mounted) return;
    _url.text = base;
    _toast(enable
        ? 'FreeLLMAPI kaydedildi ve etkinleştirildi. Model Sıralaması bölümünden sırasını ayarlayabilirsiniz.'
        : 'FreeLLMAPI ayarları kaydedildi.');
  }

  Future<void> _disable() async {
    final old = widget.providers.byId(_providerId);
    if (old == null) return;
    await widget.providers.upsert(old.copyWith(enabled: false));
    if (mounted) _toast('FreeLLMAPI kapatıldı.');
  }

  String _statusText(FreeLlmApiStatus s) {
    final b = StringBuffer(s.message);
    if (s.reachable && s.requests != null && s.tokens != null) {
      b.write('\nBu ay${s.month.isEmpty ? '' : ' (${s.month})'}: '
          '${s.requests} istek, ${s.tokens} token.');
    }
    if (s.usageNote.isNotEmpty) b.write('\n${s.usageNote}');
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.providers.byId(_providerId);
    final enabled = p?.enabled == true;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.hub_outlined, color: _cyan),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'FreeLLMAPI — çoklu ücretsiz yapay zekâ',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
              ),
              Text(
                enabled ? 'Etkin' : 'Kapalı',
                style: TextStyle(color: enabled ? const Color(0xFF2ECC71) : Colors.white54),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Onlarca ücretsiz sağlayıcıyı tek adreste toplayan açık kaynak sunucu. '
            'Kota dolunca kendi içinde sıradaki sağlayıcıya geçer. CEO ve ekipler '
            'bunu diğer yapay zekâlar gibi kullanır.',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Sunucu adresi',
              helperText: 'Tablette Termux: http://127.0.0.1:3001/v1 — bilgisayarda: http://BILGISAYAR_IP:3001/v1',
              helperMaxLines: 2,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _key,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(
              labelText: 'Sunucunuzun unified key şifresi (freellmapi-…)',
              helperText: 'Sağlayıcı anahtarı DEĞİL: FreeLLMAPI sunucusu ilk açılışta bunu kendisi üretir (panel > Keys).',
              helperMaxLines: 3,
            ),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: _route,
            isExpanded: true,
            dropdownColor: _panel,
            decoration: const InputDecoration(labelText: 'Yönlendirme türü'),
            items: [
              for (final r in FreeLlmApiRoute.all)
                DropdownMenuItem<String>(value: r.id, child: Text('${r.label}  (${r.id})')),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _route = value);
            },
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : () => _save(enable: true),
                icon: const Icon(Icons.power_settings_new),
                label: const Text('Kaydet ve etkinleştir'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _test,
                icon: _busy
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.network_check),
                label: const Text('Bağlantıyı dene'),
              ),
              if (enabled)
                TextButton(onPressed: _busy ? null : _disable, child: const Text('Kapat')),
              TextButton(
                onPressed: () => setState(() => _showHelp = !_showHelp),
                child: Text(_showHelp ? 'Kurulum notunu gizle' : 'Sunucu nasıl kurulur?'),
              ),
            ],
          ),
          if (_status != null) ...[
            const SizedBox(height: 8),
            Text(
              _statusText(_status!),
              style: TextStyle(color: _status!.reachable ? const Color(0xFF2ECC71) : const Color(0xFFFFB27A)),
            ),
            if (_status!.models.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Görünen modeller: ${_status!.models.take(12).join(', ')}'
                '${_status!.models.length > 12 ? ' …' : ''}',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ],
          if (_showHelp) ...[
            const SizedBox(height: 8),
            const Text(
              'FreeLLMAPI uygulamanın içinde değil, ayrı bir sunucu olarak çalışır (Node.js).\n'
              '1) Tablette: F-Droid\'den Termux kurun; içinde "pkg install nodejs-lts git", '
              'sonra "git clone https://github.com/tashfeenahmed/freellmapi.git", klasöre girip '
              '"npm install" ve "npm run dev" yazın (deneysel).\n'
              '2) Ya da bilgisayarda/sunucuda çalıştırın (Docker veya Node) ve adresine bu '
              'tabletten bağlanın.\n'
              '3) Sunucunun web panelinde (adres:5173) sağlayıcı anahtarlarınızı ekleyin; '
              'Keys sayfasındaki "unified key" değerini yukarıya yazın.',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }
}
