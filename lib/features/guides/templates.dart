/// Hazır rehber şablonları. Adımlar yalnız yapı önerir, içerik kullanıcıdan gelir.
class GuideTemplate {
  const GuideTemplate(this.id, this.title, this.category, this.hint, this.steps);
  final String id, title, category, hint;
  final List<String> steps;
}

const guideTemplates = [
  GuideTemplate('where', 'Evde bir şey nerede?', 'konum', 'Örn. Yedek anahtarlar, sigorta kutusu, garanti belgeleri', ['Hangi odada?', 'Hangi dolap / çekmece?', 'Nasıl tanınır (renk, etiket)?']),
  GuideTemplate('device', 'Bir cihaz nasıl kullanılır?', 'cihaz', 'Örn. Kombi, çamaşır makinesi, alarm', ['Cihaz nerede?', 'Nasıl açılır?', 'Sık kullanılan ayar', 'Sorun olursa ne yapılır?']),
  GuideTemplate('shopping', 'Alışveriş düzeni', 'alisveris', 'Örn. Haftalık market, eczane', ['Nereden alınır?', 'Düzenli alınanlar', 'Tercih edilen marka / boyut']),
  GuideTemplate('pet', 'Evcil hayvanın günlük düzeni', 'evcil', 'Örn. Mama saatleri, yürüyüş', ['Sabah', 'Akşam', 'Mama / malzeme nerede?', 'Veteriner bilgisi']),
  GuideTemplate('routine', 'Evdeki rutin bir iş', 'rutin', 'Örn. Çöplerin çıkarılması, bitkilerin sulanması', ['Ne sıklıkla?', 'Gerekli malzeme', 'Adımlar']),
  GuideTemplate('care', 'Bir yakına günlük destek', 'destek', 'Örn. Annemin haftalık alışverişi, randevu düzeni', ['Hangi gün / saat?', 'Neye ihtiyaç duyuyor?', 'Kime haber verilir?']),
  GuideTemplate('contact', 'İletişim bilgisi ve ulaşılacak kişi', 'iletisim', 'Örn. Apartman yöneticisi, tesisatçı', ['Kim?', 'Ne zaman aranır?']),
];

const guideCategories = {
  'konum': 'Nerede?',
  'cihaz': 'Cihaz',
  'alisveris': 'Alışveriş',
  'evcil': 'Evcil hayvan',
  'rutin': 'Rutin iş',
  'destek': 'Günlük destek',
  'iletisim': 'İletişim',
  'genel': 'Genel',
};

/// Parola / kart bilgisi kaydını teşvik etmemek için yumuşak uyarı.
bool looksSensitive(String text) {
  final t = text.toLowerCase();
  if (RegExp(r'\b(?:\d[ -]?){13,19}\b').hasMatch(t)) return true; // kart numarası benzeri
  return RegExp(r'(şifre|sifre|parola|password|pin kodu|cvv|iban)').hasMatch(t);
}
