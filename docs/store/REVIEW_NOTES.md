# App Review notları (App Store Connect → App Review Information)

EmuFit 1.0 "2.1 Information Needed" ile geri döndü, çünkü inceleme notu kısaydı ve ekran kaydı
yoktu. Bu not Apple'ın o mesajda sorduğu her konuyu baştan cevaplar. Aşağıdaki **Notes** metni
olduğu gibi App Store Connect'e yapıştırılır (inceleme ekibi İngilizce okur).

## Gönderimden önce doldurulacaklar
Sunucu (sırayla; yapılmadan derleme gönderilmez, not metni bunlara güveniyor):
- [ ] `npx supabase migration list` ile bak; `20261208000001_direct_handover` canlıda yoksa `npx supabase db push`.
      Yoksa devredilen iş karşıya geçmez, yanıtlanamayan istek olarak kalır.
- [ ] `npx supabase functions deploy ai-guide`
- [ ] Panel > Authentication > Sign In / Providers > "Allow anonymous sign-ins" açık.
- [ ] Panel > Authentication > SMTP: kendi posta sunucun. Varsayılan posta saatlik çok sınırlıdır; kayıt ve "Yuvanı kaydet" e-postaları gitmez.

App Store Connect:
- [ ] Demo hesap: canlı projede açılır, e-postası doğrulanır, içinde bir yuva, 2 rehber ve 2 iş olur.
      E-posta ve şifre **yalnız** App Store Connect'teki Sign-in alanına yazılır; bu dosyaya yazılmaz.
- [ ] Ekran kaydı: gerçek iPhone'dan, uygulama silinip yeniden yüklenerek, açılıştan başlayarak.
      Silmeden önce uygulamada **Oturumu kapat** (oturum Anahtar Zinciri'nde kalır, silmek yetmez).
      Sıra: Başla (ad yaz) → iş ekle ve tamamla → rehber yaz → Ailem > Davet et → Abonelik, satın alma,
      geri yükleme → **bu deneme hesabını** sil; sonra demo hesapla giriş → Sesle anlat (izin penceresi
      görünsün) → ikinci üye varsa işi devret → Oturumu kapat. Demo hesap SİLİNMEZ. Sessiz, 720p yeterli.
      App Review Information → Attachment'a yüklenir.
- [ ] İletişim bilgileri: ad, telefon (+90 biçiminde), e-posta. Ev adresi yazılmaz.

## Notes (yapıştırılacak metin)

```
Thank you for reviewing EmuYuva.

PURPOSE AND AUDIENCE
EmuYuva is a household knowledge app for families in Turkey. One family member writes
step-by-step guides for everyday tasks at home (how to run the boiler, where the spare key
is, how to feed the pet) and shares recurring chores, so that others can take over when
that person is away. The app is in Turkish. It is not a medical, financial or password tool.

HOW TO REVIEW
Option 1 - no account: on the first screen tap "Örnek yuvayı keşfet" (Explore sample home).
All main screens open with separate sample data; nothing is sent to our server.
An account is not required: "Başla" (Start) only asks for a display name. E-mail can be added
later in Settings > "Yuvanı kaydet". Voice guides need a saved account.
Option 2 - demo account (credentials in the Sign-in section): the account already has a
home ("Yuva") with guides and tasks.

Main features and where to find them (bottom tabs, left to right):
1. Yuvam (Home): today's and upcoming tasks.
2. Rehberler (Guides): open a guide, or tap the gold "+" button on this tab to create one.
3. Tasks (on Yuvam): tap "+" and tap a ready-made task to add it; mark a task done; on a task tap "Devret" to hand it
   over to another member (it moves to them immediately and they are notified).
4. Ailem (Family): invite a member with an invite code.
5. Rehberler > "+" > "Sesle anlat" (Tell by voice): see AI section below.
6. Settings (top right on Yuvam) > "Hesabı sil": deletes the account and its data inside the
   app (guideline 5.1.1(v)).

THIRD-PARTY SERVICES
- Supabase (hosting, database, sign-in), servers in Ireland (EU).
- Google Gemini API: only for the optional "Sesle anlat" feature (speech to text and a draft
  guide). Before the first use the app shows a permission dialog that names Google (Gemini
  API) and explains what is sent; if the user declines, no audio is recorded and the user
  writes the guide manually (guideline 5.1.2(i)). The audio file is deleted from our server
  after transcription. The user reviews and edits the draft before anything is saved.
- Google AdMob: one banner at the end of the Home, Tasks, Guides and Family lists. Ads are always requested as
  NON-personalized, so the app does not request App Tracking Transparency and does not access the
  IDFA. No ads appear in the sample home. Household content is never sent to the ad network.
- No analytics, no tracking.
- RevenueCat: validates the subscription. We never see payment details.

IN-APP PURCHASE
Auto-renewable subscription "EmuYuva Aile" (monthly / yearly). Where: Settings (top right on
Yuvam) > "Abonelik". It removes ads for the whole household and raises the monthly limits (voice
minutes, AI drafts, number of guides). Restore: "Satın alımları geri yükle" on the same screen.
The app is fully usable for free; no account registration is required to subscribe.

PERMISSIONS
Microphone: requested only when the user taps record in "Sesle anlat". Camera and photos:
only when the user attaches a photo to a guide. Notifications: optional.

REGIONAL DIFFERENCES
None. The app works the same in every country; the content language is Turkish.

REGULATED AREAS
None. The app does not give medical, legal or financial advice.
```

## Kullanıcıya not (Türkçe özet)
- Abonelik 1.0'da açık. İki abonelik ürünü ilk sürümle birlikte incelemeye eklenmeli (sürüm
  sayfası > In-App Purchases and Subscriptions); yoksa inceleme ekibi fiyatları göremez.
- Firebase yoksa bildirim izni istenmez; nottaki "optional" ifadesi doğru kalır.
- Menü adları ve düğme konumları gönderimden önce TestFlight sürümünde tek tek kontrol edilmeli
  (doğrulanmalı).
