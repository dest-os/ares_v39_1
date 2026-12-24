/// Sağlayıcının `/models` listesinden sohbet için makul bir varsayılan model seçer.
///
/// Amaç: kullanıcı yalnızca API anahtarını girdiğinde modelin boş kalıp sağlayıcının
/// "yapılandırılmamış" sayılmasını önlemek. Seçim her zaman Ayarlar'dan değiştirilebilir.
String? pickDefaultModel(List<String> ids) {
  var list = ids
      .map((id) => id.trim().replaceFirst(RegExp(r'^models/'), ''))
      .where((id) => id.isNotEmpty)
      .toSet()
      .toList();

  // Sohbet dışı modelleri ele.
  const blocked = <String>[
    'embed', 'whisper', 'tts', 'speech', 'audio', 'image', 'dall', 'moderation',
    'guard', 'rerank', 'stable-diffusion', 'sdxl', 'flux', 'transcri', 'ocr',
    'safety', 'clip', 'parakeet', 'orpheus', 'imagen', 'veo', 'lyria', 'aqa',
  ];
  list = list.where((id) {
    final lower = id.toLowerCase();
    return !blocked.any(lower.contains);
  }).toList();
  if (list.isEmpty) return null;

  // OpenRouter gibi listeler ücretli modelleri de içerir: ücretsiz etiketli varsa yalnızca onlar.
  final free = list.where((id) => id.toLowerCase().endsWith(':free')).toList();
  if (free.isNotEmpty) list = free;

  int score(String id) {
    final l = id.toLowerCase();
    var s = 0;
    if (l.contains('instruct') || RegExp(r'(^|[-_/])it($|[-_])').hasMatch(l)) s += 30;
    if (l.contains('chat')) s += 20;
    if (l.contains('flash')) s += 15;
    if (l.contains('versatile')) s += 15;
    for (final family in const <String>['llama', 'qwen', 'gemini', 'gemma', 'mistral', 'gpt-oss', 'deepseek']) {
      if (l.contains(family)) {
        s += 10;
        break;
      }
    }
    final size = RegExp(r'(\d+(?:\.\d+)?)b').firstMatch(l);
    if (size != null) {
      final b = double.tryParse(size.group(1) ?? '') ?? 0;
      if (b >= 7 && b <= 80) {
        s += 5;
      } else if (b < 3) {
        s -= 5;
      }
    }
    for (final bad in const <String>['preview', 'experimental', '-exp', 'thinking', 'reasoning', 'vision']) {
      if (l.contains(bad)) s -= 8;
    }
    return s;
  }

  list.sort((a, b) {
    final byScore = score(b).compareTo(score(a));
    return byScore != 0 ? byScore : a.compareTo(b);
  });
  return list.first;
}
