# ADR 0004 — Güvenilir gönderim: outbox + idempotency anahtarı

**Durum:** Kabul edildi

## Bağlam
Sipariş, ziyaret ve teslimat kayıtları çevrimdışı alınır, sonra gönderilir. İki tehlike var: değişikliğin
hiç gitmemesi (uygulama kapandı, istek yarıda kaldı) ve iki kez gitmesi (sunucu uyguladı, yanıt kayboldu,
istemci tekrar denedi).

## Karar
- Yerel değişiklik ve outbox satırı **aynı transaction'da** yazılır.
- Outbox satırının id'si istemci UUID'sidir; sunucuda `Idempotency-Key` ya da push işlem id'si olur.
  Sunucu aynı id'yi ikinci kez görürse işlemi tekrarlamaz, saklı yanıtı `duplicate` ile döner.
- Durumlar: `pending → sending → (silinir | failed | conflict | rejected)`. Çökmede `sending` kalanlar
  açılışta kuyruğa döner.
- Ağ hatası ve 5xx: üstel geri çekilme (5 sn × 2ⁿ, 15 dk tavan, ±%20 jitter). Bağlantı geri gelince ya da
  elle senkronda bekleme atlanır.
- 400/403: `rejected`, nedeniyle gösterilir; otomatik tekrar yok.
- Çok parçalı yüklemeler (teslimat kanıtı) aynı kuyruğu "direct sender" olarak kullanır.

## Sonuçlar
- "Siparişim gitti mi?" sorusunun cevabı her zaman ekranda: Bekliyor / Onaylandı / Fiyat değişti / Reddedildi.
- Ön plan ve arka plan senkronu aynı girdiyi aynı anda gönderse bile tek sipariş oluşur; kilit gerekmez.
- Testler: kaybolan yanıt sonrası tekrar gönderim, çökme kurtarma, backoff; backend'de eşzamanlı çift istek.

## Alternatifler
- **Doğrudan API çağrısı + "tekrar dene" butonu:** uygulama kapanınca değişiklik kaybolur.
- **Sunucuda içerik karşılaştırarak çift tespiti:** aynı müşteriye aynı gün verilen iki gerçek sipariş
  ayırt edilemez.
