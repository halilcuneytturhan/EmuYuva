# EmuYuva — Devam Notu (son güncelleme: 2026-12-21)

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
- Repo: `halilcuneytturhan/EmuYuva` (eski adı `emuyuva`, yönlendirme var; yerel remote yeni adrese çevrildi).
- **Tek dal `main`, GitHub'da da varsayılan dal o.** 2026-12-13'te `sadelestirme`, `claude/dazzling-ramanujan-5xmh6i` ve `iletisim-eposta` birleştirildi (onaysız devir, sade açılış, e-posta ile iletişim). 2026-12-15'te bütün eski dallar silindi; hiçbirinde `main`'de olmayan commit yoktu.
- GitHub Pages: kaynak `main` / `/docs`. Sayfalar `docs/site/` altında olduğu için adresler `https://halilcuneytturhan.github.io/EmuYuva/site/{privacy,terms,support}.html` (açılıyor, kontrol edildi).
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

## App Store ret incelemesi (2026-12-15, commit c0e2510)
- Uygulama içindeki yasal metinler (`legal_texts.dart`) doldurulup web sayfalarıyla aynı yapıldı: veri sorumlusu "EmuYuva geliştiricisi", iletişim e-postası, Google (Gemini API), Türkiye hukuku. Şirket kurulursa unvan güncellenecek.
- `PRIVACY_URL` / `TERMS_URL` ve `LISTING_TR.md` adresleri `/site/` yoluna çevrildi (eskileri 404 veriyordu).
- iPad kapatıldı (`TARGETED_DEVICE_FAMILY = 1`), yalnız iPhone. iPad ekran görüntüsü gerekmez.
- `PrivacyInfo.xcprivacy` içinden `PurchaseHistory` çıkarıldı (1.0'da satın alma yok). App Privacy formu `docs/store/APP_PRIVACY.md` ile aynı doldurulmalı.

## Açılış ve kolay kullanım (2026-12-21)
- Splash EmuAstro ile aynı tasarım (`splash_screen.dart`): `layer_emu/arc.png` katmanları, "YUVA" yazısı, yükleme çubuğu, ışıklar; zodyak yerine ev simgeli çark. Katmanların kaynağı `branding/logo.png`.
- Giriş tek ekran: Başla / Davetle katıl / Giriş yap / Örnek yuvayı keşfet. Yuva adı hazır gelir ("Bizim Ev").
- "+" bulunduğun sekmeye göre çalışır: Yuvam'da iş (`quick_add_sheet.dart`; dokunulan iş hemen eklenir, "Geri al" var), Rehberler'de rehber/ses, Ailem'de davet.
- 3 sekme var ve adları görünür. İşler sekmesi kalktı; ana ekrandaki "Tüm işleri gör" ile açılır (`/tasks`).
- CI'daki `e2e` işi düzeldi (2026-12-21): test onaysız devre uyarlandı, hesabı kaydetme akışı da posta dahil deneniyor.
- Ana ekranda "Sıradakiler" bölümü ve yeni yuvada tek öneri kartı var. Davet tek düğme, ayarları "Seçenekler" altında.
- Flutter 3.50.1 ile `flutter analyze` ve `flutter test` temiz. Gerçek cihazda ve canlı Supabase ile denenmedi.

## App Store hazırlığı (2026-12-21)
- Mağaza metni, inceleme notu, gizlilik tablosu ve ekran görüntüleri güncel uygulamaya uyarlandı. Gizli olan "Eksik bilgi provası" metinden çıktı.
- iOS dili Türkçe olarak bildirildi, uygulama dikey yöne kilitlendi (yalnız dikeyde denendi).
- Gönderim öncesi yapılacaklar `docs/store/REVIEW_NOTES.md` başında. Derleme Codemagic'te `ios-app-store` ile elle başlatılır.

## Hesapsız başla (2026-12-21)
- Başla > ad yaz > yuva açılır (`start_screen.dart`, Supabase anonim giriş). Davetle katılma da hesapsız çalışır.
- Sonradan "Yuvanı kaydet": e-posta > doğrulama > şifre (`save_account_screen.dart`). Kaydetmeden çıkışta uyarı var.
- **Canlıda açılması gereken ayar (yapılmadı):** Supabase paneli > Authentication > Sign In / Providers > "Allow anonymous sign-ins". Kapalıyken "Başla" e-postayla kayıt ekranına düşer.
- **Deploy bekliyor (yapılmadı):** `ai-guide` hesapsız kullanıcıya kapatıldı (ücretli kota aşılmasın). Ayar açılmadan önce deploy edilmeli.
- Kaydedilmeden bırakılan hesapsız yuvalar için otomatik temizlik yok.

## Kararlar
- Yapay zekâ olarak Anthropic yerine Gemini kullanılıyor. Kullanıcıya bildirilen risk: ücretsiz katmanda Google içerikleri kullanabilir (KVKK).
- 1.0 reklamsız ve aboneliksiz çıkacak (reklam kararı 2026-12-15: ATT/izleme yükü ve güven kaybı nedeniyle yok; gelir 1.1 aboneliğinden).
- RevenueCat 1.1'e kaldı.
- Ücretsiz plan: 8 kişi, 100 rehber, ayda 15 dakika.

## Sıradaki işler
1. (Yapıldı, 2026-12-21) `flutter analyze` ve `flutter test`.
2. `direct_handover` migration'ını canlıya uygula (onayla).
3. `main`'den yeni TestFlight derlemesi al. Denenecekler: bildirim izni, Gemini izin penceresi, iş devri (onaylı mı onaysız mı; inceleme notunu buna göre düzelt).
4. Yayın öncesi kalanlar: SMTP, Gemini ücretli katman, App Privacy formu, yaş derecelendirmesi, demo hesap, ekran kaydı, avukat görüşü (KVKK yurt dışı aktarım).
