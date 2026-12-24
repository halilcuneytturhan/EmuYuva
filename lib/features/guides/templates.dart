/// Hazır rehber şablonları. Adımlar yalnız yapı önerir, içerik kullanıcıdan gelir.
class GuideTemplate {
  const GuideTemplate(this.id, this.title, this.category, this.hint, this.steps);
  final String id, title, category, hint;
  final List<String> steps;
}

const guideTemplates = [
  GuideTemplate('where', 'Evde bir şey nerede?', 'konum', 'Örn. Yedek anahtarlar, sigorta kutusu, garanti belgeleri', ['Hangi odada?', 'Hangi dolap ya da çekmece?', 'Nasıl tanınır (renk, etiket)?']),
  GuideTemplate('device', 'Bir cihaz nasıl kullanılır?', 'cihaz', 'Örn. Kombi, çamaşır makinesi, alarm', ['Cihaz nerede?', 'Nasıl açılır?', 'Sık kullanılan ayar', 'Sorun olursa ne yapılır?']),
  GuideTemplate('shopping', 'Alışveriş düzeni', 'alisveris', 'Örn. Haftalık market, eczane', ['Nereden alınır?', 'Düzenli alınanlar', 'Tercih edilen marka ya da boyut']),
  GuideTemplate('pet', 'Evcil hayvanın günlük düzeni', 'evcil', 'Örn. Mama saatleri, yürüyüş', ['Sabah', 'Akşam', 'Mama ve malzeme nerede?', 'Veteriner bilgisi']),
  GuideTemplate('routine', 'Evdeki rutin bir iş', 'rutin', 'Örn. Çöplerin çıkarılması, bitkilerin sulanması', ['Ne sıklıkla yapılır?', 'Hangi malzeme gerekir?', 'Nasıl yapılır?']),
  GuideTemplate('care', 'Bir yakına günlük destek', 'destek', 'Örn. Annemin haftalık alışverişi, randevu düzeni', ['Hangi gün ve saat?', 'Neye ihtiyaç duyuyor?', 'Kime haber verilir?']),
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

// 1.0'da soru ile cevap aynı satırda kaydediliyordu; o rehberler de ayrılabilsin.
const _oldQuestions = ['Hangi dolap / çekmece?', 'Ne sıklıkla?', 'Mama / malzeme nerede?', 'Hangi gün / saat?'];

final _questions = {for (final t in guideTemplates) ...t.steps, ..._oldQuestions};

/// Kaydedilmiş adımı soru ve cevaba ayırır. Şablon sorusu ilk satırda durur;
/// kullanıcının kendi yazdığı adıma dokunulmaz (soru null döner).
({String? question, String answer}) splitStep(String step) {
  for (final q in _questions) {
    if (step == q) return (question: q, answer: '');
    if (step.startsWith('$q\n')) return (question: q, answer: step.substring(q.length + 1).trim());
    // "Sabah 08.00'de..." gibi cümleler soru sanılmasın: eski biçimde yalnız "?" ile bitenler.
    if ((q.endsWith('?')) && step.startsWith('$q ')) return (question: q, answer: step.substring(q.length + 1).trim());
  }
  return (question: null, answer: step);
}

/// Cevaplanmamış şablon sorusu boş metin verir, rehbere eklenmez.
String joinStep(String? question, String answer) {
  final a = answer.trim();
  return a.isEmpty || question == null ? a : '$question\n$a';
}

/// Parola / kart bilgisi kaydını teşvik etmemek için yumuşak uyarı.
bool looksSensitive(String text) {
  final t = text.toLowerCase();
  if (RegExp(r'\b(?:\d[ -]?){13,19}\b').hasMatch(t)) return true; // kart numarası benzeri
  return RegExp(r'(şifre|sifre|parola|password|pin kodu|cvv|iban)').hasMatch(t);
}
