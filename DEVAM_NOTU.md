# EmuYuva: Devam Notu (son güncelleme: 2026-12-24)

Başka bir hesap ya da yeni bir sohbet buradan devam etsin diye yazıldı. **Önce bu dosyayı oku.**
Kodun yapısı için `README.md`, mağaza metinleri için `docs/store/`.

## 1. Kısa özet
- EmuYuva: ailelerin ev işlerini ve ev rehberlerini paylaştığı Flutter uygulaması. Paket kimliği `com.emuyuva.app`.
- **Hedef: 1.0'ı App Store'da yayınlamak.** Reklam ve abonelik 1.0'ın içinde, açık olacak (kullanıcı kararı, 22 Aralık). 1.1'e ertelemeyi önerme.
- **Şu an:** 1.0 (build **108**), abonelik grubu ve iki abonelik 23 Aralık 21:10'da tek gönderimde **incelemeye gönderildi** (Waiting for Review). Onaylanınca kendiliğinden yayınlanır, yalnız Türkiye. 108'deki hesap silme düzeltmesi telefonda denenmedi.
- **Kaldığımız yer:** 105'te "Yuvanı kaydet" çalışmadı: Supabase'de SMTP kapalı, sınır saatte 2 e-posta. Kullanıcının kararıyla (23 Aralık) e-posta ve şifre kaldırıldı, yerine **Apple ile devam et** geldi (hesapsız yuvayı Apple hesabına bağlar; giriş de yalnız Apple). Sıradaki: Apple'ın cevabı. Ekran kaydı (`Desktop\emuyuvavideo_kucuk.mp4`, 107'de çekildi) yüklendi; "Sesle anlat" kullanıcının kararıyla kayıtta yok, notta kısaca geçiyor. Geri yükleme de kayıtta yok.

## 1b. 1.1 güncellemesi (24 Aralık, kod yazıldı)
- Kod `main` için hazır; `pubspec.yaml` sürümü **1.1.0**. **1.0 reddedilir ve yeni 1.0 build'i gerekirse `535b3bc`'den alınır**, main'den değil.
- Yapılanlar: açılış ve giriş düzeni, klavye kapanması, biten işin yerinde kalması, iş sıralama ("Bugün" kişisel ve telefonda, aile işleri ortak), "Kim yapacak?" ve Ailem > Görev ver, rehber kartları ve soru-cevap şablonları, Aile Planı düğmesi, rehber detayında banner, destek adresi `emutechn@gmail.com`.
- Aile planına eklenenler: **aylık özet** (`/summary`), **yuva rengi** (6 renk, `HouseColor`), **iPhone ana ekran widget'ı** (`ios/YuvaWidget`, veri `lib/services/home_widget.dart`). Sıralama ve görev verme ücretsiz.
- [ ] Canlıya uygulanacak (onayla): `20261224000001_task_order.sql`, `20261224000002_household_color.sql`. Yalnız ekleme yapar. Uygulanmadan ortak sıralama ve renk seçimi hata verir. Önce CI "database" yeşil olmalı.
- [ ] Apple Developer: App Group `group.com.emuyuva.app`; App ID `com.emuyuva.app.widget`; ikisinde de App Groups açık; ana uygulamanın App Store profili yenilenir, widget için yeni App Store profili alınır (**aynı sertifikayla**). Codemagic'e iki profil de getirilir. Bunlar olmadan build imzada durur.
- [ ] Widget'ın Swift kodu Windows'ta derlenemedi; ilk kez Codemagic'te derlenecek. Widget, uygulama açılınca tazelenir; başkasının eklediği iş uygulama açılana kadar görünmez.
- [ ] App Store: 1.1 "Yenilikler" metni, açıklamaya yeni özellikler, yeni ekran görüntüleri.

## 2. Çalışma kuralları
- Kullanıcıyla **Türkçe** konuş. Panel işlerini ekran ekran, tek tek anlat; ne yazacağını ve hangi düğmeye basacağını söyle.
- **Sıfırdan başlama, önce kardeş projelere bak** (`Desktop\Emu Technologies\` altı): `emuastro/DEVAM_NOTU.md` (abonelik + AdMob, en yakın örnek), `emuprompt/DEVAM_NOTU.md`, `emuezan-main/docs/APP_STORE_GONDERIM.md`, `emufit/EMUFIT_DEVAM_OZETI.md`. Kullanıcı aynı kurulumun baştan anlatılmasını istemiyor.
- Commit, push, SQL ve Edge Function deploy **yalnız kullanıcının açık onayıyla**. "pshmd" yazarsa: notu güncelle, commit, main'e push.
- Şifre, gizli anahtar (`sk_`, `.p8`, webhook şifresi), ev adresi, TC no, IBAN hiçbir dosyaya, commit'e, sohbete yazılmaz; kullanıcı panele kendisi girer.
- Kullanıcı isterse paneller Chrome'da (Claude in Chrome) yapılabilir; AdMob ve Codemagic böyle yapıldı.
- Codemagic'te yeni sertifika oluşturulmaz (EmuEzan'da 409).
- Emin olunmayan mağaza/hukuk bilgisi uydurulmaz, "doğrulanmalı" denir.
- `flutter` komutları `analysis_options.yaml`'ı kendiliğinden değiştirir; commit'ten önce `git restore analysis_options.yaml`.

## 3. Yapılanlar

### Uygulama
- Yeni simge: EMU / Yuva yazıları korundu, yayın sağından baca ve duman çıkıyor (22 Aralık, bulut oturumu). Ve 1206x2622 mağaza görselleri (`docs/store/screenshots/store_1..4`).
- **Reklam:** Yuvam, Tüm işler, Rehberler, Ailem listelerinin altında banner (`lib/features/ads/ads.dart`). Kişiselleştirilmemiş, G derecesi, takip izni (ATT) yok. Örnek yuvada ve aile planında çıkmaz. Ödüllü reklam yok (sunucu tarafı yazılmadı).
- **Abonelik ekranı EmuFit tasarımında olacak (kullanıcı isteği, 22 Aralık).** Örnek: `emufit/lib/features/premium/screens/premium_screen.dart`; renkler EmuYuva'nın bordo-altını. Testi `test/subscription_test.dart`.
- **Abonelik:** "EmuYuva Aile"; reklamsız, 60 dk ses (ücretsizde 15), 100 YZ düzenleme (30), 500 rehber (100), son 100 sürüm (5). Fiyat kodda yok, mağazadan gelir.
- Kullanılmayan arka plan yetkisi (`UIBackgroundModes`) kaldırıldı (EmuEzan ret dersi).
- 103'te düzelen, iPhone'da bulunan hatalar:
  - "Oluşturabileceğin yuva sayısına ulaştın" çıkmazı: yuva zaten varsa liste yenilenip o yuva açılır. **Listenin telefonda neden boş geldiği kesinleşmedi**; en olası neden kısa bağlantı kesintisi. Tekrarlarsa asıl neden aranmalı.
  - Örnek yuvadan çıkış saklıydı; üst şeride **Çık** düğmesi kondu.
  - Kurulum ekranındaki "Çıkış yap", hesabını kaydetmemiş kullanıcıyı artık uyarıyor.

### Sunucu (Supabase `xfjqwddchvrvzkowhowe`)
- `direct_handover` migration'ı canlıda, `ai-guide` deploy edildi, anonim giriş açık.
- `revenuecat-webhook` canlıda (v10): geri yüklemede abonelik yeni hesaba geçer (TRANSFER); test olayı ve silinmiş hesap artık 500 vermez.
- Secrets girili: `REVENUECAT_WEBHOOK_AUTH`, `REVENUECAT_SECRET_API_KEY`, `REVENUECAT_ENTITLEMENT_ID`, `GEMINI_API_KEY`, `CRON_SECRET`, `FCM_SERVICE_ACCOUNT_JSON`.
- CLI deploy yapabiliyor, ama `supabase db query --linked` 403 verdi; canlı veritabanı buradan okunamadı.

### RevenueCat
- Proje EmuYuva, uygulama "EmuYuva iOS", entitlement `family`, offering `default` (Monthly + Annual).
- In-App Purchase anahtarı EmuFit ile ortak: `Desktop\Downloads\SubscriptionKey_RFBZNWG3DR.p8`.
- Webhook "EmuYuva Supabase" aktif, test olayı **200** döndü.
- **Valid credentials** görüldü (23 Aralık). Satın alma 107'de çalıştı: "EmuYuva Aile bu yuvada etkin", sınırlar Aile planına geçti (ekran kaydında görüldü). 105/106'daki hatanın nedeni kesinleşmedi; tekrarlarsa mesajdaki koda (ör. RC2) bak.

### App Store Connect
- Kullanıcı abonelikleri açtığını bildirdi: grup "EmuYuva Aile", `emuyuva_family_monthly`, `emuyuva_family_yearly`. Metinler `docs/store/ABONELIK_TR.md`. Türkiye fiyatı: **49,99 ₺ / 449,99 ₺** (22 Aralık'ta App Store Connect'te ikisi de doğrulandı). Grupta ikisi de Level 1 (içerik aynı; aylık ile yıllık arasında geçiş üst ya da alt paket sayılmaz).
- Telefonda fiyatlar **$0.99 / $6.99** göründü; büyük ihtimalle TestFlight/Apple hesabı ABD mağazasını kullanıyor. TL gösterimi doğrulanmadı.

### AdMob (iOS)
- Uygulama kimliği `ca-app-pub-6421157294075465~1502805734`, banner `yuva_banner` `ca-app-pub-6421157294075465/3937397384`.
- "EmuYuva GDPR" mesajı yayında (İngilizce + Türkçe, üç seçenek). **IDFA mesajı açılmaz** (takip yok).
- "İnceleme gerekli / sınırlı reklam" mağazaya çıkana kadar normal; `app-ads.txt` yayında.
- Android kimlikleri hâlâ Google **test** kimliği.

### Codemagic
- İş akışı "iOS App Store (TestFlight)", dal `main`, build numarası = sayaç + 100.
- `emuyuva_yayin` grubu: `REVENUECAT_IOS_KEY`, `ADMOB_APP_ID_IOS`, `ADMOB_BANNER_IOS`. Eksik ya da test kimliğinde build bilerek durur.
- Ayarlar sayfası dalı okurken takılırsa build, Applications listesindeki **Start new build** ile başlatılır.

## 4. Yapılacaklar (sırayla)

**A. Yeni build**
- [x] Abonelik ekranı `main`'e push edildi (22 Aralık).
- [x] 1.0.0 (104) TestFlight'ta, onaylı.

**B. iPhone denemesi (yeni build, kullanıcı)**
- [x] 103'te abonelik ekranı fiyatlarla geldi; RevenueCat ürünleri okuyor.
- [ ] Yeni simge ve yeni abonelik ekranı doğru görünüyor; Aylık/Yıllık düğmesi ve kart kaydırma çalışıyor.
- [x] İki aboneliğin inceleme görseli yüklendi: `docs/store/screenshots/abonelik_inceleme.png` (uygulamanın ekranından testle üretildi, 449,99 ₺). İstenirse iPhone görüntüsüyle değiştirilir.
- [x] (107, ekran kaydında görüldü) Aylık aboneliği al. Apple penceresinde Sandbox / ücret alınmaz yazısını gör; yoksa onaylama.
- [x] (107) "EmuYuva Aile bu yuvada etkin" yazmalı, plan Aile ve 60 dk olmalı, reklam alanı kaybolmalı.
- [ ] Geri yükleme: uygulamayı silip kur, yeni yuva aç, "Satın alımları geri yükle".
- [ ] Reklam alanı (boş kalabilir; reklama tıklanmaz), örnek yuvadaki **Çık** düğmesi, bildirim izni, sesle anlatma ve Gemini izin penceresi, iş devri.

**C. Sunucu ve hesap (kullanıcı)**
- [x] Apple Developer: Sign In with Apple açıldı, App Store profili aynı sertifikayla yenilendi (15 Aralık 2027). Codemagic'teki yeni profilin adı "EmuYuva App Store Apple", eskisi silindi (23 Aralık).
- [x] App Store Connect: "Sign-in required" kapalı, yeni inceleme notu ve açıklama kayıtlı (23 Aralık). Demo hesap gerekmez.
- [ ] Bilinen eksik: hesap silinince Apple jetonu iptal edilmiyor (revoke). EmuFit'te de böyle, orada "düşük risk" diye not edildi.
- [ ] Gemini ücretli katman (öneri; ücretsizde Google içerikleri kullanabilir).

**D. Ekran kaydı (kullanıcı, denemeler hatasız bitince, gönderilecek sürümde)**
- [ ] Gerçek iPhone'da tek parça: açılış, yuva kurma, iş ekle/tamamla, rehber, Ailem ve davet, sesle anlat (izin penceresi görünsün), abonelik + satın alma + geri yükleme, çıkış/giriş, ayrı bir deneme hesabıyla hesap silme. Ayrıntı: `docs/store/REVIEW_NOTES.md`.
- [x] App Review Information > Attachment'a yükle.

**E. App Store Connect 1.0 sayfası** (22 Aralık'ta Chrome'dan dolduruldu)
- [x] Açıklama, anahtar kelime, destek ve Marketing URL, dört görsel (`store_1..4`), İngilizce inceleme notu kayıtlı.
- [x] İletişim alanları dolu (kullanıcı girdi).
- [x] Age Rating 4+ (Advertising Yes). Content Rights: üçüncü taraf içerik yok.
- [x] Satış ülkesi: yalnız Türkiye (kullanıcının ayarı).
- [x] App Privacy: `docs/store/APP_PRIVACY.md` tablosundaki 13 tür yayımlandı (22 Aralık), takip **Hayır**.
- [x] Ekran kaydı: App Review Information > Attachment.
- [x] Gönderirken 1.0, abonelik grubu ve **iki abonelik** aynı gönderime **Add for Review** ile eklenir. Atlanırsa ret gelir.
- [x] Hepsi tamamsa kullanıcı onayıyla **Submit for Review**.

**F. Yayından sonra**
- [ ] AdMob'da EmuYuva'yı App Store kaydına bağla.
- [ ] Sahipsiz kalan hesapsız yuvalar için temizlik (yok). Android: gerçek AdMob kimlikleri, imza, Play Console.
- [ ] Avukata sorulacak: Gemini'ye gönderimin KVKK yurt dışı aktarım yönü.

## 5. Teknik bilgiler
- Repo `halilcuneytturhan/EmuYuva`, tek dal `main`. Yerel klasör `Desktop\Emu Technologies\emuyuva`. GitHub Pages kaynağı `main` / `/docs`.
- CI (GitHub Actions): database, flutter, e2e. Yerelde son test (abonelik ekranıyla): 57 geçti, analiz temiz.
- `main`'e başka oturumlar da push ediyor (bulut oturumu 22 Aralık'ta 6 commit attı). İşe başlamadan `git fetch` ile bak.
- Kullanıcının bilgisayarında disk neredeyse dolu; test "yeterli yer yok" derse koddan değildir.
- Kontrol komutları: `flutter analyze --fatal-infos`, `flutter test`.
- Webhook deploy (onayla): `npx supabase functions deploy revenuecat-webhook --project-ref xfjqwddchvrvzkowhowe --use-api --no-verify-jwt`
- Firebase projesi `emuyuva`, APNs anahtarı yüklü. Yapay zekâ: Gemini.
- Yalnız iPhone (iPad kapalı), dikey, Türkçe. Hesapsız başlanır; ücretsiz hesap **bir** yuva açabilir. Hesabını kaydetmeden çıkan kullanıcı yuvasına dönemez.
- 3 sekme: Yuvam, Rehberler, Ailem. Ayarlar sağ üstteki dişli; Abonelik oradadır.
