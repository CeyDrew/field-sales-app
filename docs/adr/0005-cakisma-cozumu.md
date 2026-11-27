# ADR 0005 — Çakışma çözümü: alan bazında sunucu kazanır, sipariş kullanıcı onayıyla düzeltilir

**Durum:** Kabul edildi

## Bağlam
Cihaz saatlerce eski fiyat ve stokla çalışabilir. Bu arada merkezde fiyat değişir, stok biter.

## Karar
- **Fiyat, stok, müşteri bilgisi:** sunucu kazanır; pull bunları koşulsuz üzerine yazar.
- **Sipariş:** istemci oluşturur, sunucu fiyatı yeniden doğrular. Fiyat değiştiyse siparişi kaydetmez,
  `409 price_changed` ve yeni fiyatları döner. Temsilci eski → yeni fiyatı görür; "yeni fiyatla onayla"
  aynı anahtarla yeniden gönderir ya da siparişi iptal eder. Fiyat sessizce değişmez.
- **Stok yetmezse:** sipariş oluşur, satır `shortQuantity` ile eksik işaretlenir; sessizce düşürülmez.
- **Ziyaret notu, check-in/out, teslimat kaydı:** yalnızca sahibi yazar, append-only; çakışma olmaz.
  Gönderilmemiş yerel düzenlemesi olan satırı pull ezmez.

## Sonuçlar
- Müşteriye söylenen tutar ile faturalanan tutar arasında habersiz fark oluşmaz.
- Delta cursor'ı sunucu `rowversion`'ıdır; cihaz saati kullanılmaz, saat farkı sorun olmaz.

## Alternatifler
- **Son yazan kazanır:** temsilcinin eski fiyatı sunucu fiyatını ezer.
- **Alan bazında birleştirme (CRDT):** bu alanda çok yazarlı veri yok; karmaşıklığa değmez.
