# ADR 0007 — Mobil API'yi ayrı servis değil erp-data-assistant içinde modül olarak eklemek

**Durum:** Kabul edildi

## Bağlam
Mobil uygulama ERP'nin müşteri, ürün, stok ve sipariş verisini kullanıyor; temsilci yalnızca kendi
müşterilerini görmeli. Bu kural erp-data-assistant'ta EF Core global query filter'larıyla zaten var.

## Karar
[erp-data-assistant](https://github.com/CeyDrew/erp-data-assistant) içine `Field` modülü
(`/api/v1/field`): senkron uçları, idempotent sipariş, push, teslimat kanıtı, cihaz kaydı. Yeni rol
`Surucu`; teslimatlar şoföre göre filtrelenir. Ayrıntılar backend'deki ADR 0008'de.

## Sonuçlar
- Satır yetkisi tek yerde; mobil uç yeni bir sızıntı yolu açmaz.
- Delta için tablolara `rowversion` eklendi; cursor `MIN_ACTIVE_ROWVERSION() - 1` ile alınır, böylece
  commit edilmemiş işlemler atlanmaz.
- Tek `docker compose up` hem paneli ve AI asistanını hem mobil API'yi ayağa kaldırır.

## Alternatifler
- **Ayrı BFF servisi:** veri erişimi ve yetki kuralları ya kopyalanır ya da ağ üzerinden ikinci kez sorulur.
