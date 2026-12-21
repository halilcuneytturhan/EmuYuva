# EmuYuva

**Evdeki bilgi ve sorumluluklar birlikte yürüsün.**

EmuYuva, evde bir kişinin bildiği günlük düzeni diğer aile üyelerinin öğrenmesini ve
gerektiğinde devralmasını sağlayan, Türkçe öncelikli bir Flutter uygulamasıdır
(Android + iOS). Backend Supabase'tir.

![Yuvam](docs/screenshots/home_light.png)

## Mimari (kısa)

| Katman | Seçim |
|---|---|
| Uygulama | Flutter 3.50 / Dart, `material_ui` |
| Durum | Riverpod 3 (`lib/app/providers.dart`) |
| Yönlendirme | go_router, `StatefulShellRoute` ile 3 sekme (`lib/app/router.dart`) |
| Backend | Supabase Auth, PostgreSQL (RLS + RPC), private Storage, Edge Functions |
| Yerel | Drift: önbellek + çevrimdışı yazma kuyruğu (`lib/data/local_store.dart`) |
| Oturum | `flutter_secure_storage` (Keychain / Keystore) |
| Abonelik | RevenueCat (`purchases_flutter`), haklar sunucuda webhook ile |
| Yapay zekâ | Yalnızca `ai-guide` Edge Function üzerinden (Google Gemini: sesten metne ve rehber taslağı) |
| Push | Firebase Cloud Messaging — yalnız teslim için; Supabase'in yerleşik push servisi yok |

- `lib/data/repository.dart` tek arayüz; `SupabaseRepository` gerçek veriye, `DemoRepository`
  bellekteki örnek yuvaya bağlanır. İkisi asla karışmaz.
- Bütün yetkiler sunucuda: RLS politikaları + `SECURITY DEFINER` RPC'ler
  (`supabase/migrations/`). Arayüzdeki gizleme yalnızca kolaylık içindir.

### Tasarım

- Renkler logodan: bordo `#440820`, altın `#F2B233`, krem `#F6E7C9` (`lib/app/theme.dart`).
- Açılış (EmuAstro ile aynı): EMU harfleri → altın yuva yayı çizilir → "YUVA" belirir → ince yükleme çubuğu; arkada ışıklar ve ev simgeli çark.
- Kolaylık: "+" → işe dokun, eklendi (ben ve bugün hazır seçili; "Geri al" var).
- Alt menü (EmuFit dili): buzlu cam kapsül, üç adlı sekme (Yuvam, Rehberler, Ailem), kayan seçim hapı; yanında bulunduğun sekmeye göre ekleyen altın "+".
- Ekranlar (EmuAstro dili): sıcak kırık beyaz sayfa, mono bölüm etiketleri, kalın başlıklar, sedefli renkli bantlar.
- Yazı tipleri: Figtree, Inter Tight, IBM Plex Mono (SIL OFL).

## Kurulum

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # Drift kodu
cp .env.example.json .env.json   # değerleri doldur (sır içermez: anon key + public anahtarlar)
flutter run --dart-define-from-file=.env.json
```

`SUPABASE_URL` verilmezse uygulama yalnızca **örnek yuva** ile açılır.

### Supabase

```bash
supabase link --project-ref PROJE_REF
supabase db push                                   # migrations/
supabase secrets set --env-file supabase/functions/.env   # .env.example'dan
supabase functions deploy ai-guide revenuecat-webhook push-dispatch maintenance delete-account
```

Ardından `supabase/cron.example.sql` dosyasını doldurup bir kez çalıştırın (push kuyruğu ve
günlük temizlik). Auth ayarlarında e-posta doğrulamayı açın ve yönlendirme adresine
`emuyuva://auth-callback` ekleyin.

## Testler

```bash
flutter analyze
flutter test                                   # Dart: tekrar kuralları, arama, filtreler, akışlar, kuyruk, taşma
supabase/tests/run_local.sh                    # SQL: RLS + RPC yetki ve eşzamanlılık testleri (yerel PostgreSQL 16)
# Uçtan uca (gerçek Auth/Storage/Edge Functions, `supabase start` sonrası; ayrıntı: supabase/tests/e2e.ts başlığı)
deno run -A supabase/tests/e2e.ts
flutter test --tags screenshot --run-skipped --update-goldens test/screenshots   # ekran görüntüleri
```

Geçici uygulama simgesi `branding/app_icon.png`'den üretilir: `python3 tool/generate_icons.py`.

Yayın öncesi yapılması gerekenler ve dış servis kurulumları: [docs/YAYIN_ONCESI.md](docs/YAYIN_ONCESI.md).
