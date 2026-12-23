# Yayın öncesi ve dış kurulum listesi

## Kısa yol (sırasıyla)
1. supabase.com'da proje aç → `supabase link` → `supabase db push` → `supabase functions deploy ...` (README).
2. `config/app_config.json`: `SUPABASE_URL` ve `SUPABASE_ANON_KEY` (herkese açık anahtar) yaz, commit et.
3. App Store Connect'te `com.emuyuva.app` uygulama kaydı; Codemagic'te `ios-app-store` workflow'u → TestFlight.
4. Mağaza metni, ekran görüntüleri, App Privacy, inceleme notları: `docs/store/`.
5. GitHub → Settings → Pages: kaynak `/docs` klasörü → gizlilik/koşullar/destek adresleri yayına girer.
6. İsteğe bağlı: RevenueCat anahtarları (abonelik görünür olur), `AI_ENABLED=true` + sunucu anahtarları (sesle anlatma görünür olur), Firebase (aileler arası bildirim).


Bu listedekiler kodla çözülemeyen, hesap / anahtar / hukuki bilgi gerektiren adımlardır.

## 1. Gerçek şirket ve iletişim bilgileri (tek yer)

Aşağıdaki yer tutucular `lib/features/settings/legal_texts.dart` içinde
`[YAYIN ÖNCESİ EKLENECEK]` olarak işaretlidir; ayrıca `.env.json` alanları:

| Bilgi | Nerede |
|---|---|
| Veri sorumlusu / şirket unvanı, adres | `legal_texts.dart` (gizlilik + koşullar) |
| Destek e-postası | `SUPPORT_EMAIL` + `legal_texts.dart` |
| Gizlilik ve koşullar web adresi | `PRIVACY_URL`, `TERMS_URL` (mağaza zorunlu) |
| Yapay zekâ / transkripsiyon sağlayıcı adları | `legal_texts.dart` |
| Uygulanacak hukuk | `legal_texts.dart` (koşullar) |

Metinler taslaktır; hukuki inceleme gerekir.

## 2. Supabase

- Proje oluşturma (ücretli plan kararı sizde), `supabase db push`, fonksiyonları deploy.
- Auth: Apple sağlayıcısı açık (Client IDs: `com.emuyuva.app`), "Allow manual linking" ve
  "Allow anonymous sign-ins" açık. Uygulama e-posta göndermez; SMTP gerekmez.
- `pg_cron` ve `pg_net` eklentilerini açıp `supabase/cron.example.sql`'i çalıştırma.
- Sırlar: `supabase/functions/.env.example`.

## 3. RevenueCat ve mağaza ürün eşleştirmesi

| Öğe | Değer |
|---|---|
| Entitlement kimliği | `family` (`REVENUECAT_ENTITLEMENT_ID`) |
| Offering | `default` (current) |
| Paketler | `$rc_monthly`, `$rc_annual` |
| App Store ürünleri | örn. `emuyuva_family_monthly`, `emuyuva_family_yearly` (otomatik yenilenen, aynı abonelik grubu) |
| Google Play ürünleri | örn. `emuyuva_family` aboneliği; `monthly` ve `yearly` temel planları |
| app_user_id | Supabase kullanıcı kimliği (uygulama `Purchases.configure(appUserID)` ile ayarlar) |
| Webhook URL | `https://PROJE_REF.supabase.co/functions/v1/revenuecat-webhook` |
| Webhook Authorization | `REVENUECAT_WEBHOOK_AUTH` ile aynı rastgele değer |
| Secret API key (v1) | `REVENUECAT_SECRET_API_KEY` — webhook olayı RevenueCat REST API'den yeniden doğrulanır |

Fiyatlar mağazadan gelir; uygulamada sabit fiyat yoktur. Mağazada girilecek fiyatlar:

| Paket | Türkiye fiyatı | Not |
|---|---|---|
| Aylık | **49,99 ₺** | App Store / Play Console'da TRY fiyatı olarak seçilir |
| Yıllık | **449,99 ₺** | Aylık 37,50 ₺'ye gelir, aylığa göre ~%25 tasarruf |

Diğer ülkeler için mağazanın bu fiyattan otomatik ürettiği karşılıklar kullanılabilir.

Not: RevenueCat webhook'ları HMAC
imzası yerine panelde tanımlanan `Authorization` başlığıyla doğrulanır; ek güvence olarak her olay
RevenueCat REST API'den abone kaydı okunarak teyit edilir.

## 4. Push bildirimleri (Firebase)

- Firebase projesi; Android ve iOS uygulaması (`com.emu.emuyuva`).
- iOS: APNs Auth Key'i Firebase'e yükleme, Xcode'da Push Notifications yeteneği.
- `.env.json`: `FIREBASE_*` alanları. Sunucu: `FCM_SERVICE_ACCOUNT_JSON`.
- Firebase yapılandırılmazsa yerel hatırlatmalar çalışır, kullanıcılar arası push gönderilmez.

## 5. Yapay zekâ

- `GEMINI_API_KEY` (sesten metne ve rehber taslağı; Google AI Studio). Ücretsiz katmanda Google içerikleri ürün geliştirmek için kullanabilir; yayında ücretli katman önerilir (doğrulanmalı).
- Anahtar yoksa fonksiyon `503 ai_not_configured` döner; uygulama yazarak devam etmeyi önerir,
  kota tüketilmez, sahte sonuç gösterilmez.

## 6. Mağaza

- Android imzalama anahtarı (`android/key.properties`), Play Console hesabı, veri güvenliği formu.
- iOS: Apple Developer hesabı, bundle id, App Privacy formu, hesap silme (uygulama içinde var).
- Nihai uygulama simgesi: `branding/app_icon.png` değiştirilip `python3 tool/generate_icons.py`.
