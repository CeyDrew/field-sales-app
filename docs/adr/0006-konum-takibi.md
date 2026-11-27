# ADR 0006 — Konum takibi: ön plan servisi, pil ve gizlilik dengesi

**Durum:** Kabul edildi

## Bağlam
Yönetici ziyaret ve teslimat rotasını görmek ister; çalışan mesai dışında izlenmek istemez; sürekli GPS
pili bitirir.

## Karar
- Konum yalnızca kullanıcı **Mesai**'yi açınca kaydedilir. Android'de bildirimli ön plan servisi
  (geolocator `foregroundNotificationConfig`): Doze altında yaşar, kullanıcı takibin açık olduğunu görür.
- Dakikada bir ya da 50 m'de bir; doğruluğu 100 m'den kötü fix atılır.
- Pingler yerelde birikir, senkronda tek `location.batch` olarak gider; gönderilenler 1 gün sonra silinir.
- İzin reddi hata değildir: uygulama konumsuz çalışır, check-in konumsuz kaydedilir.

## Sonuçlar
- Bir saatlik çevrimdışı çalışma 60 değil 1 istek.
- Arka plan konum izni (`ACCESS_BACKGROUND_LOCATION`) istenmez; servis ön planda, bildirim görünür.
- iOS yalnızca derleme kontrolü olduğundan iOS'ta konum davranışı cihazda denenmedi.

## Alternatifler
- **Periyodik arka plan görevinde konum:** Android 15 dakikanın altını garanti etmez, rota kopuk olur.
- **Sürekli yüksek doğruluklu akış:** pil maliyeti kabul edilemez.
