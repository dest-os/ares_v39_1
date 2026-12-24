# DEST-OS ARES V37 — FreeLLMAPI entegrasyonu (V36k üzerine)

Kaynak: https://github.com/tashfeenahmed/freellmapi (MIT lisans; metni third_party/FREELLMAPI_LICENSE.txt)

## Ne eklendi (gerçek, çalışan parçalar)
- Sağlayıcı zincirine "FreeLLMAPI (çoklu ücretsiz AI)" satırı (Ayarlar > AI Kataloğu / Model Sıralaması / API Anahtarları).
  CEO ve ekipler bunu diğer yapay zekâlar gibi çağırır; kota (HTTP 429) dolunca iş sıradakine devredilir.
- Ayarlar > Genel AI Ayarları içinde "FreeLLMAPI" kartı: sunucu adresi, unified key, yönlendirme türü
  (auto, auto:fast, auto:smart, auto:reliable, auto:cheap, auto:balanced, fusion), "Bağlantıyı dene"
  (model listesi + aylık kullanım /v1/usage), kaydet/etkinleştir/kapat, kısa kurulum notu.
- Mevcut kullanıcı kayıtları ve anahtarlar korunur; yeni kayıt kapalı gelir (anahtar girilince etkinleşir).
- Test: test/infrastructure/freellmapi/freellmapi_client_test.dart

## ÖNEMLİ: FreeLLMAPI uygulamanın içine gömülü değildir
FreeLLMAPI bir Node.js/TypeScript sunucusudur (yaklaşık 885 dosya, 87 sağlayıcı). Dart'a çevrilemez ve
Flutter içinde çalıştırılamaz. Ayrı bir sunucu olarak çalışır: tablette Termux (deneysel) ya da
bilgisayar/sunucuda. Ofis uygulaması ona OpenAI uyumlu /v1 adresinden bağlanır.

## Bu pakette OLMAYAN FreeLLMAPI özellikleri (sunucunun kendi panelinde kalır)
Web paneli (anahtar yönetimi, zincir sıralama, analiz), görsel/video/ses üretim uçları, embeddings, MCP sunucusu,
Anthropic/Gemini/Ollama uyumluluk uçları, yedekleme, canlı model kataloğu aboneliği. Bunlar sunucuda zaten çalışır;
ofis uygulamasına ayrıca ekran yazılmadı. Sohbet/metin üretimi ve durum/kullanım gösterimi entegredir.

## Test durumu
Bu pakette Flutter/Dart derlemesi ve testleri ÇALIŞTIRILMADI (geliştirme ortamında Flutter yok). Derleme GitHub Actions'ta yapılır.
