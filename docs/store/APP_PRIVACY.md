# App Store Connect → App Privacy cevapları

Takip (tracking): **Hayır**. Reklam: **Yok**. Üçüncü taraf analitik: **Yok**.

| Veri türü | Toplanıyor | Kullanıcıya bağlı | Amaç |
|---|---|---|---|
| E-posta adresi | Evet (hesap kaydedilirse) | Evet | Uygulama işlevi (hesap) |
| Ad | Evet | Evet | Uygulama işlevi (aile içinde görünen ad) |
| Kullanıcı kimliği | Evet | Evet | Uygulama işlevi |
| Diğer kullanıcı içeriği (rehberler, işler) | Evet | Evet | Uygulama işlevi |
| Fotoğraflar | Evet (isteğe bağlı ek) | Evet | Uygulama işlevi |
| Ses verisi | Evet (sesle anlat açıksa; metne çevrilince silinir) | Evet | Uygulama işlevi |
| Satın alma geçmişi | Hayır (1.0'da satın alma yok; abonelik açılınca Evet) | - | - |
| Cihaz kimliği (bildirim anahtarı) | Evet (bildirim açıksa) | Evet | Uygulama işlevi |

`ios/Runner/PrivacyInfo.xcprivacy` bu tabloyla aynıdır.

**Üçüncü taraf yapay zekâ (Apple 5.1.2(i)):** "Sesle anlat" kullanılırsa ses kaydı ve metin
Google'a (Gemini API) gider. Uygulama bunu ilk kullanımda sağlayıcı adını söyleyerek sorar
(`voice_capture_screen.dart`, "İzin veriyorum / İzin verme"). İzin verilmezse ses hiç kaydedilmez.
Ses verisi ve "Diğer kullanıcı içeriği" satırları bu yüzden "Evet" kalır; amaç yine "Uygulama işlevi".

**Doğrulanmalı (avukat):** Google'a gönderim KVKK açısından yurt dışına aktarım sayılabilir;
açık rıza metninin bu hâliyle yeterli olup olmadığı sorulmalı. Gemini'nin ücretsiz katmanında
Google içerikleri ürün geliştirmede kullanabilir; yayında ücretli katman önerilir.

Google Play → Veri güvenliği formu: aynı türler; veriler aktarımda şifrelenir; kullanıcı silme talep edebilir (uygulama içi "Hesabı sil").
