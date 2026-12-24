# DEST-OS ARES V39 — Ataç (dosya ekleme) ve FreeLLMAPI düzenlemesi

(V37 FreeLLMAPI ve V38 bağlantı düzeltmeleri bu pakette de vardır.)

## FreeLLMAPI neden "anahtar" istiyor?
Sorulan anahtar bir sağlayıcı (Gemini, Groq…) anahtarı DEĞİLDİR. FreeLLMAPI sunucusu kendi şifresini ("unified key", `freellmapi-…`)
ilk açılışta kendisi üretir; sunucunun web panelindeki Keys sayfasında görünür. Ofis uygulaması sunucuya bu şifreyle bağlanır.
Sağlayıcı anahtarlarını (Gemini, Groq vb.) ise sunucunun panelinde eklersiniz.
- FreeLLMAPI artık "Ücretsiz" sekmesinde görünür (V37'de "Sınırlı ücretsiz"ti; eski kayıt otomatik taşınır).
- Genel AI Ayarları > FreeLLMAPI kartında ve katalog açıklamasında anahtarın ne olduğu yazıyor.

## Ataç simgesi artık çalışıyor
Sohbet ekranında ataç simgesi (ve "+" menüsü ile Dosyalar bölümü) şunları sunar:
- Dosya seç: birden çok dosya (en çok 8, her biri en çok 5 MB). Okunanlar: Word (.docx), Excel (.xlsx), PowerPoint (.pptx),
  metin/Markdown/CSV/TSV/JSON/XML/HTML/log, kod dosyaları (dart, py, js, java, kt, c, cpp, sql…).
- Panodan yapıştır, belge metni yaz/yapıştır, eklenenleri görme/kaldırma.
- Eklenen metin bir sonraki mesajla CEO ve ekiplere gider. Bulut modellerde toplam yaklaşık 24.000 karakter (dosya başına paylaştırılır),
  küçük yerel modelde 4.000 karakter; kısaltma olursa belgede belirtilir.

## Sınırlar (dürüst not)
- PDF içeriği okunamaz (güvenilir PDF metin çıkarma için ek kütüphane gerekir). Çözüm: PDF'i Word/metin olarak dışa aktarın.
- Görseller eklenebilir ama yapay zekâ göremez (görsel gönderme/vision desteği yok). Ses/video desteklenmez.
- Eski .doc/.xls/.ppt (OOXML olmayan) formatlar desteklenmez.

## Yeni bağımlılıklar (pubspec.yaml)
file_picker ^10.1.0, archive ^3.6.1 → GitHub Actions `flutter pub get` indirir. Android izni gerekmez (sistem dosya seçicisi).

## Test durumu
Flutter/Dart bu ortamda yok: kod DERLENMEDİ, testler ÇALIŞTIRILMADI. Yeni test: test/application/office/attachment_reader_test.dart.
Derleme hatası olursa Actions logunu gönderin.
