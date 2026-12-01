// Ürün içi taslak metinler. Şirket unvanı, adres ve iletişim bilgisi
// doğrulanmadığı için yer tutucu olarak bırakıldı (bkz. docs/YAYIN_ONCESI.md).

const privacyDraft = '''
Bu metin EmuYuva uygulamasında kişisel verilerin nasıl işlendiğini özetler.

Veri sorumlusu: [YAYIN ÖNCESİ EKLENECEK: şirket unvanı, adres, iletişim]

İşlenen veriler
• Hesap: e-posta adresi, görünen ad.
• Yuva içeriği: oluşturduğun rehberler, adımlar, işler, ekler ve geri bildirimler.
• Ses kayıtları: yalnızca sesten metne dönüştürmek için işlenir; başarılı dönüşümden sonra silinir. Yarım kalan kayıtlar en geç 24 saat içinde temizlenir.
• Cihaz bilgisi: bildirim gönderebilmek için cihaz bildirim anahtarı.
• Abonelik: mağaza satın alım durumu (ödeme bilgilerine erişmeyiz; ödemeyi App Store / Google Play işler).

Amaçlar
• Uygulamanın çalışması, içeriğin seçtiğin kişilerle paylaşılması, hatırlatma ve bildirimler, abonelik haklarının doğrulanması.

Yapay zekâ
• Sesli anlatımın metne dönüştürülmesi ve rehber taslağı hazırlanması için metin, servis sağlayıcılara sunucumuz üzerinden iletilir. Taslak kaydetmeden önce sana gösterilir.

Paylaşım ve görünürlük
• "Sadece ben" içerikleri yuva sahibi ve yöneticiler dahil kimse göremez.
• İçerikler reklam amacıyla kullanılmaz veya satılmaz.

Hizmet sağlayıcılar
• Barındırma ve veritabanı: Supabase. Bildirim: Firebase Cloud Messaging. Abonelik: RevenueCat. Yapay zekâ ve transkripsiyon sağlayıcıları: [YAYIN ÖNCESİ EKLENECEK].

Saklama ve silme
• Silinen rehberler 30 gün çöp kutusunda tutulur, sonra kalıcı olarak silinir.
• Hesabını uygulama içinden silebilirsin. Hesap silme mağaza aboneliğini iptal etmez.

Hakların
• Verilerini uygulama içinden dışa aktarabilir, düzeltebilir ve silebilirsin. Talepler için: [YAYIN ÖNCESİ EKLENECEK: destek adresi]
''';

const termsDraft = '''
EmuYuva, hanedeki günlük bilgi ve sorumlulukların paylaşılmasına yardımcı olan bir uygulamadır.

• EmuYuva bir parola yöneticisi değildir. Banka şifreleri, kart bilgileri veya hesap parolaları kaydetmemeni öneririz.
• EmuYuva tıbbi, hukuki veya güvenlik kararı vermez. Sağlıkla ilgili rehberler yalnızca aile içi düzeni aktarır; profesyonel tavsiyenin yerini tutmaz.
• Paylaştığın içerikten sen sorumlusun; başkalarına ait özel bilgileri izinleri olmadan ekleme.
• Bildirimler ve hatırlatmalar cihaz ve işletim sistemi ayarlarına bağlıdır; her zaman zamanında ulaşacakları garanti edilemez.
• Abonelikler App Store veya Google Play üzerinden yönetilir ve iptal edilene kadar yenilenir. Ücretsiz plana dönüldüğünde verilerin silinmez; plan sınırları yeni içerik eklemeyi kısıtlayabilir.
• Hizmet sağlayıcı: [YAYIN ÖNCESİ EKLENECEK: şirket unvanı, adres, uygulanacak hukuk, iletişim]
''';
