/// Kullanıcının söylediği göreli tarih ifadesini yuva saat dilimindeki
/// "bugün"e göre kesin tarihe çevirir. Tanınmayan ifade için null döner;
/// arayüz bu durumda tarihi kullanıcıya seçtirir (tahmin yapılmaz).
DateTime? resolveRelativeDate(String phrase, DateTime todayInHouseholdTz) {
  final p = phrase.toLowerCase().trim();
  final t = DateTime(todayInHouseholdTz.year, todayInHouseholdTz.month, todayInHouseholdTz.day);
  if (p.isEmpty) return null;
  if (p.contains('bugün')) return t;
  if (p.contains('öbür gün') || p.contains('ertesi gün')) return t.add(const Duration(days: 2));
  if (p.contains('yarın')) return t.add(const Duration(days: 1));
  if (p.contains('haftaya')) return t.add(const Duration(days: 7));
  if (p.contains('gelecek ay') || p.contains('önümüzdeki ay')) return DateTime(t.year, t.month + 1, 1);
  const days = {'pazartesi': 1, 'salı': 2, 'çarşamba': 3, 'perşembe': 4, 'cuma': 5, 'cumartesi': 6, 'pazar': 7};
  // "cumartesi" "cuma"yı, "pazartesi" "pazar"ı içerdiği için uzun adlar önce denenir.
  final ordered = days.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
  for (final name in ordered) {
    if (p.contains(name)) {
      var diff = (days[name]! - t.weekday) % 7;
      if (diff == 0) diff = 7;
      return t.add(Duration(days: diff));
    }
  }
  return null;
}
