// Ürün içi metinler. docs/site/privacy.html ve terms.html ile aynı tutulmalı.

const privacyDraft = '''
Bu metin EmuYuva uygulamasında kişisel verilerin nasıl işlendiğini özetler.

Veri sorumlusu: EmuYuva geliştiricisi. İletişim: m.oglu34@icloud.com

İşlenen veriler
• Hesap: görünen ad ve rastgele kullanıcı kimliği; yuvanı Apple ile kaydedersen Apple'ın verdiği kimlik numarası ve e-posta adresi (e-postanı gizlersen Apple'ın ürettiği adres).
• Yuva içeriği: oluşturduğun rehberler, adımlar, işler, ekler ve geri bildirimler.
• Ses kayıtları: yalnızca sesten metne dönüştürmek için işlenir; başarılı dönüşümden sonra silinir. Yarım kalan kayıtlar en geç 24 saat içinde temizlenir.
• Cihaz bilgisi: bildirim gönderebilmek için cihaz bildirim anahtarı.
• Abonelik: mağaza satın alım durumu (ödeme bilgilerine erişmeyiz; ödemeyi App Store / Google Play işler).

Amaçlar
• Uygulamanın çalışması, içeriğin seçtiğin kişilerle paylaşılması, hatırlatma ve bildirimler, abonelik haklarının doğrulanması.

Yapay zekâ
• "Sesle anlat" özelliğini kullanırsan, ses kaydın ve ondan çıkan metin yazıya dökülmesi ve rehber taslağı hazırlanması için sunucumuz üzerinden Google'a (Gemini API) iletilir. Bu yalnızca özelliği ilk kullanışında verdiğin açık izinle yapılır; izin vermezsen rehberi yazarak oluşturabilirsin. Taslak kaydetmeden önce sana gösterilir.

Paylaşım ve görünürlük
• "Sadece ben" içerikleri yuva sahibi ve yöneticiler dahil kimse göremez.
• İçerikler reklam amacıyla kullanılmaz veya satılmaz.

Reklamlar
• Uygulamada Google AdMob reklamları gösterilir. Reklamlar kişiselleştirilmeden istenir; takip izni istenmez ve yuva içeriğin reklam için Google'a gönderilmez. Google, reklamı göstermek ve ölçmek için IP adresinden yaklaşık konum, cihaz tanımlayıcısı, reklam etkileşimi ve teknik performans verisi işleyebilir.
• Avrupa Birliği ve İngiltere'de reklamdan önce izin sorulur; tercihini Ayarlar'dan değiştirebilirsin.

Hizmet sağlayıcılar
• Barındırma ve veritabanı: Supabase (sunucular İrlanda'da, Avrupa Birliği). Bildirim: Firebase Cloud Messaging. Abonelik: RevenueCat. Yapay zekâ ve ses kaydını metne dönüştürme: Google (Gemini API). Reklam: Google AdMob.

Saklama ve silme
• Silinen rehberler 30 gün çöp kutusunda tutulur, sonra kalıcı olarak silinir.
• Hesabını uygulama içinden silebilirsin. Hesap silme mağaza aboneliğini iptal etmez.

Hakların
• Verilerini uygulama içinden dışa aktarabilir, düzeltebilir ve silebilirsin. Talepler için: m.oglu34@icloud.com
''';

const termsDraft = '''
EmuYuva, hanedeki günlük bilgi ve sorumlulukların paylaşılmasına yardımcı olan bir uygulamadır.

• EmuYuva bir parola yöneticisi değildir. Banka şifreleri, kart bilgileri veya hesap parolaları kaydetmemeni öneririz.
• EmuYuva tıbbi, hukuki veya güvenlik kararı vermez. Sağlıkla ilgili rehberler yalnızca aile içi düzeni aktarır; profesyonel tavsiyenin yerini tutmaz.
• Paylaştığın içerikten sen sorumlusun; başkalarına ait özel bilgileri izinleri olmadan ekleme.
• Bildirimler ve hatırlatmalar cihaz ve işletim sistemi ayarlarına bağlıdır; her zaman zamanında ulaşacakları garanti edilemez.
• Abonelikler App Store veya Google Play üzerinden yönetilir ve iptal edilene kadar yenilenir. Ücretsiz plana dönüldüğünde verilerin silinmez; plan sınırları yeni içerik eklemeyi kısıtlayabilir.
• Hizmet sağlayıcı: EmuYuva geliştiricisi; Türkiye Cumhuriyeti hukuku uygulanır. İletişim: m.oglu34@icloud.com
''';
