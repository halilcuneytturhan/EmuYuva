# EmuYuva — Devam Notu (son güncelleme: 2026-12-13)

Yeni bir Claude hesabı / oturumu buradan devam etsin diye yazıldı. Önce bunu, sonra `README.md`'yi oku.

## Ortak kurallar (bütün EMU projeleri)
- Kullanıcıyla **Türkçe** konuş, adım adım git.
- Commit, push, SQL çalıştırma ve Edge Function deploy'u **yalnız kullanıcının açık onayıyla** yapılır.
- Ev adresi, TC numarası, şifre ve API anahtarları hiçbir dosyaya, commit'e veya nota yazılmaz.
- Mağazaya göndermeden önce tam kontrol listesi, tam inceleme notu ve ekran kaydı hazırlanır (EmuFit 2.1 reddi).
- Codemagic'te yeni sertifika oluşturulmaz (EmuEzan'da 409 hatası).
- Emin olunmayan mağaza ve hukuk bilgisi uydurulmaz, "doğrulanmalı" diye işaretlenir.
- Diğer projelerin notları: `Desktop\emuezan-main\docs\DEVAM_NOTU.md` (ortak kuralların kaynağı), `emufit\EMUFIT_DEVAM_OZETI.md`, `emumini\DEVAM_NOTU.md`, `emuboykot-main\DEVAM.md`, `emumakrofis-main\docs\DEVAM_NOTU.md`, `emuprompt\DEVAM_NOTU.md`, `emuastro\DEVAM_NOTU.md`, `gidertakip\DEVAM_NOTU.md`.

## GitHub
- Repo: `halilcuneytturhan/emuyuva`.
- **Ana dal artık `main`.** 2026-12-13'te açıldı ve şu dallar birleştirildi:
  - `sadelestirme` (3d4a5de): prova ve geri bildirim gizlendi, görünürlük 2 seçenek, onaysız devir (`20261208000001_direct_handover.sql`), tek yuva.
  - `claude/dazzling-ramanujan-5xmh6i` (8b38193): açılış sadeleştirildi, tek `assets/brand/logo.png`, tanıtım sayfaları.
  - `iletisim-eposta` (f07a365): iletişim adresi e-posta yapıldı (`config/app_config.json`, `docs/site/*.html`).
- Eski dallar silinmedi. GitHub'daki varsayılan dal hâlâ `claude/dazzling-ramanujan-5xmh6i` olabilir. Settings → Branches bölümünden `main` yapılmalı (kullanıcı yapar).
- `gh` girişi PowerShell keyring'de.
- **Doğrulanmadı:** Bu makinedeki Flutter SDK, projenin istediği 3.50.3'ten eski. Bu yüzden birleşik `main` üzerinde `flutter analyze` ve `flutter test` çalıştırılamadı. Önce Flutter güncellenmeli (`flutter upgrade`), sonra ikisi çalıştırılmalı.
- Yeni sadeleştirme migration'ı (`direct_handover`) canlı Supabase'e uygulandı mı, belli değil. `npx supabase migration list` ile kontrol et. `db push` yalnız onayla yapılır.

## Supabase
- Proje ref: `xfjqwddchvrvzkowhowe`. Kullanıcının 2026-12-06'da açtığı yeni hesapta, bölge eu-west-1.
- İşlem öncesi `npx supabase projects list` ile doğru hesapta olduğunu doğrula. emuastro ve emukim eski hesapta.
- Kurulu olanlar: tüm migration'lar (06.12 itibarıyla), 5 Edge Function (ai-guide, revenuecat-webhook, push-dispatch, maintenance, delete-account) ve pg_cron (bildirim her dakika, temizlik her gece).
- Secrets: GEMINI_API_KEY, CRON_SECRET, FCM_SERVICE_ACCOUNT_JSON, REVENUECAT_ENTITLEMENT_ID. Değerleri Supabase panelinde duruyor, buraya yazılmaz.

## Firebase
- Proje `emuyuva`. APNs anahtarı yüklendi. Uygulama kimlikleri `config/app_config.json` dosyasında.

## Kararlar
- Yapay zekâ olarak Anthropic yerine Gemini kullanılıyor. Kullanıcıya bildirilen risk: ücretsiz katmanda Google içerikleri kullanabilir (KVKK).
- 1.0 aboneliksiz çıkacak. RevenueCat 1.1'e kaldı.
- Ücretsiz plan: 8 kişi, 100 rehber, ayda 15 dakika.

## Sıradaki işler
1. GitHub'da varsayılan dalı `main` yap.
2. Flutter'ı güncelle, `main` üzerinde `flutter analyze` ve `flutter test` çalıştır.
3. `direct_handover` migration'ını canlıya uygula (onayla).
4. `main`'den yeni TestFlight derlemesi al. Denenecekler: bildirim izni, Gemini izin penceresi, iş devrinde diğer telefona bildirim gelmesi.
5. Yayın öncesi kalanlar: SMTP, Gemini ücretli katman, GitHub Pages (`/docs`), App Privacy formu, yaş derecelendirmesi, demo hesap, ekran kaydı, avukat görüşü (KVKK yurt dışı aktarım).
