# ADR 0003 — Durum yönetimi: Riverpod (code generation)

**Durum:** Kabul edildi

## Bağlam
Bağımlılıklar katmanlı (config → Dio → API → repository → ekran); testlerde her katman değiştirilebilmeli;
async veri (stream, future) ekranda tek tip durumla gösterilmeli.

## Karar
Riverpod 3 + riverpod_generator. Repository'ler `keepAlive` provider, ekran verisi `@riverpod` stream
provider (`AsyncValue`), oturum ve senkron durumu `Notifier`.

## Sonuçlar
- Testler `ProviderScope(overrides: [...])` ile sahte sunucu, bellek içi veritabanı ya da sabit oturum
  verir; global singleton yok.
- Arka plan isolate'i aynı provider'ları kendi `ProviderContainer`'ıyla kullanır.
- `ref.watch` build içinde bağımlılık kurar, `ref.read` callback'te tek seferlik okur. Interceptor'daki
  `onSessionExpired` gibi geri çağrılar `read` kullanır; döngüsel bağımlılık oluşmaz.

## Alternatifler
- **Bloc:** olay/durum ayrımı net, ama ekran başına daha çok tören kodu; DI ayrıca gerekir.
- **Provider + ChangeNotifier:** derleme zamanı güvenliği ve override desteği zayıf.
