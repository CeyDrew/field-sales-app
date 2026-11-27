# Mobil API sözleşmesi (`/api/v1/field`)

erp-data-assistant içindeki `Field` modülü. JSON camelCase, tarih ISO-8601 UTC, enum'lar string.
Hatalar RFC 9457 ProblemDetails (`title`, `detail`, gerekirse `code` ve ek alanlar).

## Roller

| Rol (sunucu adı) | Erişim |
|---|---|
| `SatisTemsilcisi` | kendi müşterileri, ürün/fiyat/stok, kendi siparişleri (son 90 gün), kendi ziyaret planı |
| `Surucu` | yalnızca kendine atanmış teslimatlar (müşteri adı/adres/konum ve kalemler teslimat içinde) |
| `Yonetici` | hepsi |

Driver kullanıcıları JWT'de `driver_id` claim'i taşır; `/auth/me` ve login yanıtındaki `user` nesnesinde `driverId`.
Demo: `surucu@erp.local`, `surucu2@erp.local` (şifre `Demo123!`).

## GET /sync/changes?since={cursor}&limit={n}

`cursor` opak string (SQL Server rowversion, 16 haneli hex). İlk senkronda boş ya da `0`. `limit` varsayılan
500, en çok 1000 (varlık türü başına). Sunucu yanıt anındaki `MIN_ACTIVE_ROWVERSION() - 1` değerini üst sınır
alır; böylece commit edilmemiş işlemler atlanmaz. Yanıt:

```json
{
  "cursor": "00000000000007D3",
  "hasMore": false,
  "serverTime": "2026-11-27T09:00:00Z",
  "warehouses": [{ "id": 1, "code": "IST", "name": "İstanbul Depo", "city": "İstanbul" }],
  "customers": [{ "id": 12, "code": "C00012", "name": "...", "city": "İzmir", "address": "...",
                  "phone": "...", "email": "...", "latitude": 38.42, "longitude": 27.14,
                  "creditLimit": 50000.00, "balance": 12500.50 }],
  "products": [{ "id": 3, "sku": "SKU-0003", "barcode": "8690000000034", "name": "...",
                 "category": "...", "unit": "Adet", "unitPrice": 129.90, "isActive": true }],
  "stock": [{ "productId": 3, "warehouseId": 1, "quantity": 140 }],
  "orders": [{ "id": 901, "orderNumber": "SM-2026-000001", "clientRequestId": "uuid|null",
               "customerId": 12, "warehouseId": 1, "orderDate": "...", "status": "Confirmed",
               "totalAmount": 1299.00,
               "lines": [{ "productId": 3, "productName": "...", "quantity": 10, "unitPrice": 129.90,
                           "discountRate": 0.0, "lineTotal": 1299.00, "shortQuantity": 0 }] }],
  "visits": [{ "id": 5, "customerId": 12, "plannedDate": "2026-11-27", "sequence": 1,
               "status": "Planned", "checkInAt": null, "checkOutAt": null, "note": null }],
  "deliveries": [{ "id": 7, "orderId": 901, "orderNumber": "SP-2026-000123", "plannedDate": "2026-11-27",
                   "sequence": 1, "status": "Assigned", "customerName": "...", "address": "...",
                   "city": "...", "phone": "...", "latitude": 41.0, "longitude": 29.0,
                   "items": [{ "productName": "...", "quantity": 4, "unit": "Koli" }],
                   "deliveredAt": null, "failureReason": null, "recipientName": null, "note": null,
                   "hasProof": false }],
  "tombstones": [{ "entity": "customer", "id": 44 }]
}
```

- Temsilci için `deliveries` boş; sürücü için yalnızca `warehouses` ve `deliveries` dolu.
- Bir türde `limit` dolarsa `hasMore: true`; istemci dönen `cursor` ile tekrar çağırır (upsert idempotent,
  tekrar gelen satır sorun değil).
- `balance` = açık faturaların (toplam − tahsilat) toplamı; fatura/tahsilat değişince müşteri yeniden gelir.
- `stock`: hareket gören ürünlerin tüm depolardaki bakiyesi.
- Tombstone: müşteri başka temsilciye geçti, ürün pasifleşti, ziyaret/teslimat kaldırıldı ya da yeniden atandı.
- Visit status: `Planned | CheckedIn | Completed | Skipped`. Delivery status: `Assigned | Delivered | Failed`.
- Demo planlayıcı: temsilci için bugüne ziyaret yoksa 6 ziyaret, sürücü için bugüne teslimat yoksa 8 teslimat
  (onaylı siparişler sevk edilerek) oluşturulur.

## POST /orders  (header `Idempotency-Key: <uuid>`)

```json
{ "customerId": 12, "warehouseId": 1, "note": null,
  "lines": [{ "productId": 3, "quantity": 10, "unitPrice": 129.90, "discountRate": 0 }] }
```

- `201` → `{ "order": <sync'teki order nesnesi>, "shortLines": [{ "productId": 3, "requested": 10, "available": 6 }] }`.
  Sipariş `Confirmed`, numara `SM-yyyy-NNNNNN` (DB sequence). Stok yetmeyen satır düşürülmez:
  `shortQuantity` > 0 olarak kaydedilir.
- Aynı anahtar + aynı gövde → aynı yanıt, aynı sipariş; `Idempotent-Replayed: true` başlığı.
- Aynı anahtar + farklı gövde → `422`, `code: "idempotency_key_reused"`.
- İstemcinin fiyatı güncel değilse → `409`, `code: "price_changed"`, `lines: [{ productId, clientUnitPrice,
  unitPrice }]`, `newTotal`. Kaydedilmez; istemci yeni fiyatlarla aynı anahtarla tekrar gönderebilir.
- Anahtar yok → `400`. Müşteri görünmüyorsa → `404`.

## POST /sync/push

```json
{ "operations": [{ "id": "uuid", "type": "visit.checkIn", "payload": { } }] }
```

En çok 100 işlem; sırayla, her biri ayrı kaydedilir. Her işlem `id` ile idempotent.

| type | payload |
|---|---|
| `order.create` | `/orders` gövdesi (anahtar = işlem `id`) |
| `visit.checkIn` | `{ visitId, at, latitude?, longitude? }` |
| `visit.checkOut` | `{ visitId, at, note? }` |
| `delivery.complete` | `{ deliveryId, at, recipientName, note?, latitude?, longitude? }` |
| `delivery.fail` | `{ deliveryId, at, reason: CustomerAbsent|AddressNotFound|Refused|Damaged|Other, note? }` |
| `location.batch` | `{ points: [{ id, at, latitude, longitude, accuracy }] }` |

Yanıt `200`:

```json
{ "results": [{ "id": "uuid", "status": "applied|duplicate|rejected|conflict",
                "code": "price_changed|not_found|forbidden|validation|domain|null",
                "message": "...", "data": { } }] }
```

`order.create` başarıda `data` = `/orders` 201 gövdesi; fiyat değiştiyse `status: conflict`, `code: price_changed`,
`data: { lines, newTotal }`.

## POST /deliveries/{id}/proof  (multipart)

`photo` (image/jpeg|png, ≤ 5 MB) ve `signature` (image/png, ≤ 1 MB), ikisi zorunlu; içerik imzası (magic
bytes) kontrol edilir. Yalnızca teslimatın sürücüsü. `204`. Tekrar yükleme üzerine yazar.

## POST /devices

`{ installationId, platform: "android|ios", appVersion, pushToken? }` → `204` (kullanıcı + installationId upsert).

## Uygulamadaki farklar (backend, faz 2)

- Pasif ürünler `products` içinde gelmez, yalnızca tombstone olarak gelir (`isActive` hep `true`).
- `Idempotency-Key` eksik ya da UUID değilse `400`, `code: "validation"`.
- Doğrulama hataları (kanıt dosyası tipi/boyutu dahil) `400` ValidationProblemDetails.
- Push `data`: ziyaret işlemleri güncel ziyaret nesnesi; `delivery.complete` → `{deliveryId, status, orderStatus}`;
  `delivery.fail` → `{deliveryId, status, failureReason}`; `location.batch` → `{accepted, duplicates}`.
  Aynı işlem id'si farklı gövdeyle → `rejected`, `code: "validation"`.
- Ziyaret ve teslimat senkronu son 7 günün `plannedDate`'i ile sınırlı; yönetici tüm teslimatları görür.
- Demo planlayıcı sevk ettiği siparişe fatura da keser; şehirde yeterli onaylı sipariş yoksa demo sipariş üretir.
