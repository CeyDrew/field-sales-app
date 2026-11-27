# Saha Satış ve Teslimat

[![CI](https://github.com/CeyDrew/field-sales-app/actions/workflows/ci.yml/badge.svg)](https://github.com/CeyDrew/field-sales-app/actions/workflows/ci.yml)
[![coverage](https://img.shields.io/endpoint?url=https://raw.githubusercontent.com/CeyDrew/field-sales-app/badges/coverage.json)](.github/workflows/ci.yml)
[![tests](https://img.shields.io/endpoint?url=https://raw.githubusercontent.com/CeyDrew/field-sales-app/badges/tests.json)](app/test)

Saha satış temsilcileri ve teslimat şoförleri için **offline-first** Flutter uygulaması. İnternet yokken
müşteri, ürün, stok ve fiyatı görür; sipariş alır, ziyaret ve teslimat kaydeder. Bağlantı gelince
değişiklikler sunucuyla senkronlanır; her işlem **bir kez** gider, çakışmalar kurala göre çözülür.

Backend [erp-data-assistant](https://github.com/CeyDrew/erp-data-assistant)'ın `Field` modülü: aynı veri,
aynı satır yetkisi. Temsilci yalnızca kendi müşterilerini, şoför yalnızca kendine atanmış teslimatları görür.

<p align="center">
  <img src="docs/screenshots/offline-order.gif" width="300"
       alt="Uçak modunda sipariş alınıyor, bağlantı gelince bir kez gönderiliyor ve sipariş numarası geliyor">
</p>

*Uçak modunda sipariş → "Bekliyor" → bağlantı geri gelir → sunucu siparişi bir kez kaydeder, numara gelir.*

## Öne çıkanlar

- **UI yalnızca yerel veritabanından okur.** Drift (SQLite) tek doğruluk kaynağı; ekranlar `watch()`
  stream'ine bağlı. Ağ durumu yalnızca senkron rozetini değiştirir.
- **Outbox + idempotency anahtarı.** Yerel değişiklik ve kuyruk satırı tek transaction'da. Satır id'si
  sunucuda `Idempotency-Key`: yanıt kaybolup tekrar gönderilse bile tek sipariş. Üstel geri çekilme + jitter,
  çökme kurtarma, bağlantı dönünce anında yeniden deneme.
- **Delta senkron.** Sunucu `rowversion` cursor'ı (`MIN_ACTIVE_ROWVERSION() - 1`), tombstone ile silinenler,
  cursor sayfayla aynı transaction'da ilerler. Cihaz saati kullanılmaz.
- **Çakışma ekranı.** Fiyat değiştiyse sunucu kaydetmez; temsilci eski → yeni fiyatı görüp onaylar ya da iptal
  eder. Stok yetmeyen satır sessizce düşmez, "eksik" işaretlenir.
- **Token yenileme yarışı çözülü.** 5 istek aynı anda 401 alırsa tek refresh; sunucunun refresh token
  reuse tespiti kullanıcıyı atmaz. Ağ hatası oturumu kapatmaz.
- **Şoför akışı.** Rota sırası (en yakın komşu + 2-opt, cihazda), fotoğraf + imza ile teslimat kanıtı
  (multipart, outbox üzerinden), teslim edilemedi nedeni, barkodla etiket doğrulama.
- **Konum.** Yalnız mesai açıkken, Android ön plan servisi; dakikada bir ya da 50 m'de bir, pingler yerelde
  birikir ve tek batch gider. İzin yoksa uygulama konumsuz çalışır.
- **Arka plan ve bildirim.** WorkManager ile 15 dk'da bir senkron; sonuç yerel bildirimle, dokununca sipariş
  açılır. `fieldsales://orders/123` deep link'i kilit ekranından sonra da hedefe gider.
- **Güvenlik.** Token'lar `flutter_secure_storage`'da; çevrimdışı açılan PIN kilidi (salt + iterasyonlu
  HMAC-SHA256, 5 hatalı denemede cihaz silinir); HTTP log'unda gövde, başlık, query yok.

## Ekranlar

| | | | |
|---|---|---|---|
| ![Bugün](docs/screenshots/today.png) | ![Müşteriler](docs/screenshots/customers.png) | ![Müşteri detayı](docs/screenshots/customer-detail.png) | ![Fiyat değişti](docs/screenshots/price-conflict.png) |
| Bugün: ziyaret planı, mesai, bekleyen işlemler | Müşteriler ve cari bakiye | Bakiye, kalan limit, son siparişler | Çakışma: eski → yeni fiyat |
| ![Katalog](docs/screenshots/catalog.png) | ![Senkron](docs/screenshots/sync.png) | ![Teslimatlar](docs/screenshots/deliveries.png) | ![Teslimat](docs/screenshots/delivery-detail.png) |
| Katalog, stok, barkodla arama | Senkron ve bekleyen işlemler | Şoför: günün rotası | Teslimat: kalemler, etiket, kanıt |
| ![Koyu tema](docs/screenshots/today-dark.png) | ![Giriş](docs/screenshots/login.png) | | |
| Koyu tema | Giriş (oturum düşmüş) | | |

Görüntüler uygulamanın kendi ekranlarıdır; `test/screenshots` testi sahte sunucu verisiyle ve gerçek
fontlarla çizer (`flutter test test/screenshots --tags screenshots --run-skipped --update-goldens`,
ardından `tool/make_gif.sh`).

## Mimari

```mermaid
flowchart LR
  U[Temsilci / Şoför] --> UI[Flutter UI<br/>Riverpod]
  UI -->|watch| DB[(Drift / SQLite<br/>tek doğruluk kaynağı)]
  UI -->|yerel yazma + outbox<br/>tek transaction| DB
  SE[Senkron motoru<br/>açılış · bağlantı · aşağı çek · 15 dk] -->|1. push| API[erp-data-assistant<br/>/api/v1/field]
  SE -->|2. pull: delta, cursor| API
  SE --> DB
  GPS[Konum servisi<br/>mesai açıkken] --> DB
  API --> SQL[(SQL Server<br/>satır yetkisi)]
```

### Senkron sırası

```mermaid
sequenceDiagram
  participant UI
  participant DB as Drift
  participant Outbox
  participant API as /api/v1/field
  UI->>DB: sipariş + kalemler
  UI->>Outbox: order.create (id = Idempotency-Key)
  Note over UI,Outbox: tek transaction
  loop bağlantı / tetik
    Outbox->>API: POST /sync/push [işlemler]
    alt applied / duplicate
      API-->>Outbox: sipariş (no, durum, eksik satırlar)
      Outbox->>DB: cihaz kopyası sunucu siparişiyle değişir
    else conflict (price_changed)
      API-->>Outbox: yeni fiyatlar
      Outbox->>UI: çakışma ekranı → onayla (aynı anahtar) / iptal
    else ağ hatası
      Outbox->>Outbox: backoff + jitter
    end
    API-->>DB: GET /sync/changes?since=cursor → upsert + tombstone + yeni cursor
  end
```

### Uygulama yapısı

```
app/lib/
├── core/        # config, Dio + auth interceptor, Drift, outbox, senkron motoru, konum, bildirim, tema
├── features/
│   ├── auth/       # giriş, token yenileme, PIN kilidi
│   ├── customers/  # müşteri listesi, detay, cari bakiye
│   ├── catalog/    # ürün, fiyat, stok, barkod
│   ├── orders/     # sepet, siparişlerim, çakışma
│   ├── visits/     # ziyaret planı, check-in/out
│   ├── deliveries/ # rota, kanıt, teslim edilemedi
│   ├── map/        # OpenStreetMap
│   └── sync/       # senkron ekranı
└── main_dev.dart, main_demo.dart
```

Kararlar: [docs/adr](docs/adr) · API sözleşmesi: [docs/api-contract.md](docs/api-contract.md)

## Çalıştırma (3 adım)

Gereksinim: Docker, Flutter 3.41 (stable), Android emülatörü ya da cihaz.

```bash
# 1. Backend (panel, AI asistanı ve mobil API birlikte)
git clone https://github.com/CeyDrew/erp-data-assistant.git && cd erp-data-assistant
docker compose up -d --build

# 2. Uygulama bağımlılıkları ve kod üretimi
git clone https://github.com/CeyDrew/field-sales-app.git && cd field-sales-app/app
flutter pub get && dart run build_runner build

# 3. Emülatörde çalıştır (API: 10.0.2.2:5080)
flutter run -t lib/main_dev.dart --dart-define-from-file=config/dev.json
```

Gerçek cihaz için `config/demo.json` içindeki LAN IP'sini yazıp `-t lib/main_demo.dart
--dart-define-from-file=config/demo.json`. Hazır APK her CI çalışmasında artifact olarak üretilir.

**Demo hesapları** (şifre `Demo123!`, giriş ekranında tek dokunuşla doldurulur):

| E-posta | Rol | Görür |
|---|---|---|
| `temsilci@erp.local` | Satış temsilcisi | Kendi müşterileri, katalog, siparişleri, ziyaret planı |
| `surucu@erp.local` | Şoför (İstanbul) | Kendine atanmış teslimatlar |
| `surucu2@erp.local`, `surucu3@erp.local` | Şoför (Ankara, İzmir) | Kendine atanmış teslimatlar |

Uçak modu denemesi: giriş yap, bir senkron bekle, uçak modunu aç, sipariş al ("Bekliyor"), uçak modunu kapat;
sipariş numarası gelir ve sunucuda tek kayıt olur. Deep link: `adb shell am start -a
android.intent.action.VIEW -d "fieldsales://orders/1"`.

## Test

```bash
cd app
flutter test                                  # unit, widget, golden, uçtan uca akış
flutter test --coverage && dart run tool/coverage.dart --min 70
flutter test integration_test/app_test.dart   # cihaz/emülatör gerekir
```

- **Unit:** token yenileme yarışı, PIN, pull (cursor, tombstone, bekleyen düzenleme), outbox (kayıp yanıt,
  backoff, çökme kurtarma, çakışma, ret), rota planlayıcı, konum seyreltme, arka plan senkronu, deep link.
- **Widget:** giriş, sepet → bekleyen sipariş, şoför teslim edilemedi akışı, çakışma onayı, erişilebilirlik
  kuralları (dokunma alanı, etiket, kontrast), 2x yazı boyutu, tema ve dil.
- **Golden:** platformdan bağımsız alchemist CI goldens (açık/koyu).
- **Uçtan uca:** giriş → PIN → ilk senkron → uçak modu → sipariş → bağlantı → tek gönderim. Aynı akış widget
  testi olarak her makinede, `integration_test` olarak CI'da Android emülatöründe koşar.
- **CI:** format, analyze (very_good_analysis), test + coverage eşiği, emülatörde integration test, release
  APK, macOS'ta imzasız iOS derlemesi.

## Teknoloji

Flutter 3.41 · Dart 3.11 · Riverpod 3 (generator) · go_router · Drift · Dio · flutter_secure_storage ·
workmanager · flutter_local_notifications · geolocator · flutter_map (OpenStreetMap) · mobile_scanner ·
image_picker · signature · app_links · intl/ARB (tr, en) · mocktail · alchemist

Backend: .NET 10, EF Core, SQL Server, xUnit + Testcontainers ([erp-data-assistant](https://github.com/CeyDrew/erp-data-assistant)).

## Kısıtlar

- Yalnızca yerel çalışır; store yayını yok. Harita karoları için internet gerekir, işaretler offline görünür.
- iOS CI'da yalnızca imzasız derleme kontrolüdür; iOS'ta arka plan senkronu kaydedilmez.
- Veri sentetiktir (erp-data-assistant tohumlaması).

## Lisans

MIT
