# DEST-OS ARES V38 — "Anahtarlarım başka yerde çalışıyor ama ofiste yapay zekâdan cevap alınamıyor" düzeltmesi

V37'deki FreeLLMAPI eklemesi (V37_NOTLAR_TR.md) bu pakette de vardır.

## Bulunan nedenler (kod incelemesiyle; sizin cihazınızda çalıştırılarak doğrulanmadı)
1. **Model boş kalıyordu.** Katalogdaki Groq, OpenRouter, Gemini, Mistral gibi sağlayıcıların model alanı boş geliyordu.
   Model boşken sağlayıcı "yapılandırılmamış" sayılıyor, anahtar girilince otomatik etkinleşmiyor ve CEO ona hiç istek göndermiyordu.
   Sonuç: anahtar doğru olsa bile "CEO için yapay zekâ bağlı değil" ya da "Hiçbir yapay zekâ cevap veremedi".
2. **Geçici 429 bütün günü bitiriyordu.** Bir sağlayıcı bir kez "çok fazla istek / kota" (HTTP 429) dönünce uygulama onu
   gün sonuna kadar kapatıyordu. Dakikalık hız sınırı bile (ücretsiz katmanlarda çok yaygın) sağlayıcıyı bütün gün devre dışı bırakıyordu.
   "Kaydet ve test et" düğmesi de aynısını yapıyordu.
3. **temperature reddi.** İstek her zaman temperature=0 gönderiyordu; bunu kabul etmeyen yeni modeller HTTP 400 dönüyordu.

## Düzeltmeler
- Anahtar kaydedilince / "Kaydet ve test et" denince / uygulama açılınca: modeli boş ücretsiz sağlayıcılar için sağlayıcının kendi
  model listesinden uygun bir model seçilir ve sağlayıcı etkinleştirilir (OpenRouter'da yalnızca ":free" modeller; ücretli sağlayıcılara dokunulmaz).
  Seçilen model AI Kataloğu'ndan değiştirilebilir. Liste alınamazsa nedeni yazılır.
- Kota/hız sınırı artık kısa süreli bekleme: hız sınırında 2 dk, günlük kotada 30 dk sonra sağlayıcı yeniden denenir;
  başarılı olursa "kota doldu" işareti kendiliğinden kalkar. Uygulama yeniden açılınca hemen yeniden denenir.
  Hepsi beklemedeyse kullanıcı şimdi istediği için bir kez daha denenir. Sizin koyduğunuz günlük sınır (Kullanım & Limitler) aynen geçerlidir.
- İstek HTTP 400 ve "temperature" hatası alırsa temperature olmadan bir kez daha gönderilir.
- Hata metinleri netleşti: "model adı boş" ve "kota/hız sınırı bildirdi; ~N dk sonra yeniden denenecek" gibi.

## Hâlâ çalışmazsa
Sohbette çıkan "Hiçbir yapay zekâ cevap veremedi: - …" satırlarını (her sağlayıcı için nedenini yazar) olduğu gibi gönderin.

## Test durumu
Flutter/Dart bu ortamda yok: kod DERLENMEDİ, testler ÇALIŞTIRILMADI. Yeni testler:
test/application/office/default_model_picker_test.dart, test/application/office/free_remote_temperature_retry_test.dart.
Derleme GitHub Actions'ta yapılır; hata çıkarsa logu gönderin.
