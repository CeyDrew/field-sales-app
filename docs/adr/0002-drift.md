# ADR 0002 — Yerel veritabanı: Drift

**Durum:** Kabul edildi

## Bağlam
İlişkisel veri (müşteri, sipariş, kalem, stok), join'li sorgular (ürün + depolara göre stok toplamı),
transaction (yerel değişiklik + outbox) ve reaktif okuma gerekiyor.

## Karar
Drift: SQLite üzerinde tip güvenli sorgular, `watch()` ile reaktif stream, transaction ve batch, test için
`NativeDatabase.memory()`.

## Sonuçlar
- Para kuruş olarak `int`; Türkçe arama için cihazda katlanmış `searchKey` kolonu (SQLite LIKE yalnız
  ASCII katlar, "Işık" ile "isik" eşleşmez).
- Testler gerçek SQLite ile, bellek içinde koşar; sahte veritabanı yok.
- Codegen: riverpod_generator'ın Drift satır sınıflarını görmesi için Drift ayrı build target'ta
  `not_shared` builder ile önce üretilir (`app/build.yaml`).
- Arka plan isolate'i aynı dosyayı `shareAcrossIsolates` ile tek bağlantı üzerinden kullanır.

## Alternatifler
- **Isar / Hive:** nesne ve anahtar-değer depoları; join ve çok tablolu transaction zayıf.
- **sqflite:** ham SQL, tip güvenliği ve reaktif sorgu yok; Drift bu katmanı onun üstüne ekliyor.
