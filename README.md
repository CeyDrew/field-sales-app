# Saha Satış ve Teslimat

[![CI](https://github.com/CeyDrew/field-sales-app/actions/workflows/ci.yml/badge.svg)](https://github.com/CeyDrew/field-sales-app/actions/workflows/ci.yml)

Saha satış temsilcileri ve teslimat şoförleri için **offline-first** Flutter uygulaması. İnternet yokken
müşteri, ürün, stok ve fiyatı görür; sipariş alır, ziyaret ve teslimat kaydeder. Bağlantı gelince
değişiklikler [erp-data-assistant](https://github.com/CeyDrew/erp-data-assistant) ile senkronlanır.

> Geliştirme sürüyor. Fazlar tamamlandıkça bu sayfa güncellenir.

## Geliştirme

```bash
cd app
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run -t lib/main_dev.dart --dart-define-from-file=config/dev.json
```

`dev` emülatörden `10.0.2.2:5080` adresindeki API'ye bağlanır; `demo` için `config/demo.json` içindeki
LAN IP'sini düzenleyin.
