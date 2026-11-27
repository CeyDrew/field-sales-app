# ADR 0001 — Offline-first: UI yalnızca yerel veritabanından okur

**Durum:** Kabul edildi

## Bağlam
Saha temsilcisi ve şoför gün boyu bodrum katlarda, depolarda, şehir dışında; bağlantı gelip gider. Ekran
ağdan okursa her kopukluk boş liste, dönen çark ya da kaybolan form demek. Kullanıcı "çalışıyor mu?" diye
düşünmemeli.

## Karar
- Drift (SQLite) tek doğruluk kaynağıdır. Her ekran Drift `watch()` stream'ine bağlıdır.
- Ağ katmanı yalnızca veritabanına yazar: pull delta'yı uygular, push sonucu satırları günceller.
- Ağ durumu ekran içeriğini değiştirmez; yalnızca app bar'daki senkron rozetini değiştirir.
- Yerel yazma ile outbox girdisi aynı transaction'dadır (ADR 0004).

## Sonuçlar
- Uçak modunda bütün ekranlar açılır; ilk senkron dışında bağlantı gerekmez.
- Sunucudan gelen değişiklik ekrana kendiliğinden yansır (stream); ekranlar "yenile" mantığı taşımaz.
- Veri modeli iki yerde (sunucu ve cihaz) tutulur; sözleşme `docs/api-contract.md`'de.
- Cihazdaki veri kullanıcıya aittir: başka kullanıcı girerse veritabanı silinir.

## Alternatifler
- **Önbellekli ağ (ör. Dio cache):** okuma için yeterli, yazma ve kuyruk için değil.
- **Ekran başına "online ise ağ, değilse cache":** iki kod yolu, tutarsız durumlar, test edilmesi zor.
