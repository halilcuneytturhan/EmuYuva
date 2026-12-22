# EmuYuva: Devam Notu (son güncelleme: 2026-12-22)

Başka bir hesap ya da yeni bir sohbet buradan devam etsin diye yazıldı. **Önce bu dosyayı oku.**
Kodun yapısı için `README.md`, mağaza metinleri için `docs/store/`.

## 1. Kısa özet
- EmuYuva: ailelerin ev işlerini ve ev rehberlerini paylaştığı Flutter uygulaması. Paket kimliği `com.emuyuva.app`.
- **Hedef: 1.0'ı App Store'da yayınlamak.** Reklam ve abonelik 1.0'ın içinde, açık olacak (kullanıcı kararı, 22 Aralık). 1.1'e ertelemeyi önerme.
- **Şu an:** TestFlight'ta **1.0.0 (103)** var (commit `e4421e3`). İncelemeye henüz **gönderilmedi**. 103'te yeni simge ve yeni abonelik ekranı **yok**; yeni build gerekiyor.
- **Kaldığımız yer:** Abonelik ekranı EmuFit'teki tasarıma getirildi (kaydırmalı Aylık/Yıllık kartları). Kod testlerden geçti, bu not yazıldığında kullanıcının bilgisayarında **push onayı bekliyordu** (`git log` / `git status` ile bak). Sonra yeni iOS build'i, ardından satın alma denemesi (bölüm 4).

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
- Doğrulanmadı: uygulama sayfasında **Valid credentials** yazdığı. EmuFit'te satın alma bu yüzden çalışmamıştı.

### App Store Connect
- Kullanıcı abonelikleri açtığını bildirdi: grup "EmuYuva Aile", `emuyuva_family_monthly`, `emuyuva_family_yearly`. Metinler `docs/store/ABONELIK_TR.md`. Türkiye fiyatı: **49,99 ₺ / 399,99 ₺** (panelde bu fiyatların girili olduğu doğrulanmadı).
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
- [ ] Abonelik ekranı değişikliğini `main`'e push et, CI yeşil olunca Codemagic'te build başlat (ikisi de onayla).

**B. iPhone denemesi (yeni build, kullanıcı)**
- [x] 103'te abonelik ekranı fiyatlarla geldi; RevenueCat ürünleri okuyor.
- [ ] Yeni simge ve yeni abonelik ekranı doğru görünüyor; Aylık/Yıllık düğmesi ve kart kaydırma çalışıyor.
- [ ] Satın almadan **önce** abonelik ekranının görüntüsünü al: iki aboneliğin inceleme görseli bu olacak (103'ün görüntüsü eski tasarım, kullanılmaz).
- [ ] App Store Connect'te iki ürünün **Review Information > Screenshot** alanına yükle.
- [ ] Aylık aboneliği al. Apple penceresinde Sandbox / ücret alınmaz yazısını gör; yoksa onaylama.
- [ ] "EmuYuva Aile bu yuvada etkin" yazmalı, plan Aile ve 60 dk olmalı, reklam alanı kaybolmalı.
- [ ] Geri yükleme: uygulamayı silip kur, yeni yuva aç, "Satın alımları geri yükle".
- [ ] Reklam alanı (boş kalabilir; reklama tıklanmaz), örnek yuvadaki **Çık** düğmesi, bildirim izni, sesle anlatma ve Gemini izin penceresi, iş devri.

**C. Sunucu ve hesap (kullanıcı)**
- [ ] SMTP: Supabase > Authentication > SMTP. EmuFit'teki Resend düzeni örnek; gönderen adı `EmuYuva`. Yoksa doğrulama e-postaları güvenilir gitmez.
- [ ] Demo hesap: canlıda aç, e-postasını doğrula, içine 1 yuva, 2 rehber, 2 iş koy. Şifre yalnız App Store Connect'e yazılır.
- [ ] Gemini ücretli katman (öneri; ücretsizde Google içerikleri kullanabilir).

**D. Ekran kaydı (kullanıcı, denemeler hatasız bitince, gönderilecek sürümde)**
- [ ] Gerçek iPhone'da tek parça: açılış, yuva kurma, iş ekle/tamamla, rehber, Ailem ve davet, sesle anlat (izin penceresi görünsün), abonelik + satın alma + geri yükleme, çıkış/giriş, ayrı bir deneme hesabıyla hesap silme. Ayrıntı: `docs/store/REVIEW_NOTES.md`.
- [ ] App Review Information > Attachment'a yükle.

**E. App Store Connect 1.0 sayfası** (hangi alanların dolu olduğu doğrulanmadı, tek tek bak)
- [ ] Ad, alt başlık, açıklama, anahtar kelime: `docs/store/LISTING_TR.md`. Görseller: `store_1..4`.
- [ ] Marketing URL `https://halilcuneytturhan.github.io/`; gizlilik ve destek `https://halilcuneytturhan.github.io/EmuYuva/site/{privacy,support}.html`.
- [ ] Age Rating: Advertising **Yes** (beklenen sonuç 4+).
- [ ] App Privacy: `docs/store/APP_PRIVACY.md` tablosu, takip **Hayır**.
- [ ] Ülkeler: AB'nin 27 ülkesi ve Çin kapalı (DSA adresi herkese açık olduğu için; EmuEzan'daki gibi). Uygulama ücretsiz.
- [ ] İnceleme notu: `docs/store/REVIEW_NOTES.md` > Notes. Menü adlarını son sürümle karşılaştır. İletişim bilgisi ve demo hesap.
- [ ] Build seç: **son TestFlight sürümü** (103 ve öncesi gönderilmez).
- [ ] **In-App Purchases and Subscriptions** bölümünden iki aboneliği de 1.0'a ekle. Atlanırsa ret gelir.
- [ ] Hepsi tamamsa kullanıcı onayıyla **Submit for Review**.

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
