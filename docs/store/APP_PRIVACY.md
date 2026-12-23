# App Store Connect → App Privacy cevapları

Takip (tracking): **Hayır**. Reklam: **Var** (Google AdMob, kişiselleştirilmemiş). Üçüncü taraf analitik: **Yok**.

| Veri türü | Toplanıyor | Kullanıcıya bağlı | Amaç |
|---|---|---|---|
| E-posta adresi | Evet (yuva Apple ile kaydedilirse; Apple'ın gizli adresi olabilir) | Evet | Uygulama işlevi (hesap) |
| Ad | Evet | Evet | Uygulama işlevi (aile içinde görünen ad) |
| Kullanıcı kimliği | Evet | Evet | Uygulama işlevi |
| Diğer kullanıcı içeriği (rehberler, işler) | Evet | Evet | Uygulama işlevi |
| Fotoğraflar | Evet (isteğe bağlı ek) | Evet | Uygulama işlevi |
| Ses verisi | Evet (sesle anlat açıksa; metne çevrilince silinir) | Evet | Uygulama işlevi |
| Satın alma geçmişi (Purchase History) | Evet (abonelik; RevenueCat) | Evet | Uygulama işlevi |
| Cihaz kimliği (bildirim anahtarı, reklam) | Evet | Evet | Uygulama işlevi + Üçüncü taraf reklam |
| Yaklaşık konum (Coarse Location; IP'den, reklam) | Evet | Evet | Üçüncü taraf reklam |
| Reklam verisi (Advertising Data) | Evet | Evet | Üçüncü taraf reklam + Analiz |
| Ürün etkileşimi (Product Interaction) | Evet | Evet | Üçüncü taraf reklam + Analiz |
| Performans verisi (Performance Data) | Evet | Evet | Üçüncü taraf reklam + Analiz |
| Kilitlenme verisi (Crash Data) | Evet | Hayır | Üçüncü taraf reklam + Analiz |

Son altı satırın reklam kısmı Google'ın açıklamasından alındı (https://developers.google.com/admob/ios/privacy/data-disclosure)
ve AdMob SDK'sının kendi gizlilik bildirimiyle gelir. `ios/Runner/PrivacyInfo.xcprivacy` yalnız uygulamanın kendi
topladıklarını sayar.

**Üçüncü taraf yapay zekâ (Apple 5.1.2(i)):** "Sesle anlat" kullanılırsa ses kaydı ve metin
Google'a (Gemini API) gider. Uygulama bunu ilk kullanımda sağlayıcı adını söyleyerek sorar
(`voice_capture_screen.dart`, "İzin veriyorum / İzin verme"). İzin verilmezse ses hiç kaydedilmez.
Ses verisi ve "Diğer kullanıcı içeriği" satırları bu yüzden "Evet" kalır; amaç yine "Uygulama işlevi".

**Doğrulanmalı (avukat):** Google'a gönderim KVKK açısından yurt dışına aktarım sayılabilir;
açık rıza metninin bu hâliyle yeterli olup olmadığı sorulmalı. Gemini'nin ücretsiz katmanında
Google içerikleri ürün geliştirmede kullanabilir; yayında ücretli katman önerilir.

Google Play → Veri güvenliği formu: aynı türler; veriler aktarımda şifrelenir; kullanıcı silme talep edebilir (uygulama içi "Hesabı sil").
