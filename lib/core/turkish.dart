/// Türkçe büyük/küçük harf ve aksan katlama. Sunucudaki `tr_fold` ile aynı.
String trFold(String s) {
  const from = 'İIıŞşĞğÜüÖöÇçÂâÎîÛû';
  const to = 'iiissgguuooccaaiiuu';
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch.toLowerCase());
  }
  return b.toString();
}

bool trContains(String haystack, String needle) => trFold(haystack).contains(trFold(needle.trim()));

/// Türkçe büyük harf: "cihaz" → "CİHAZ" (Dart'ın toUpperCase'i "CIHAZ" yapar).
String trUpper(String s) => s.replaceAll('i', 'İ').toUpperCase();

const _months = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'];
const _days = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];

String trDate(DateTime d, {bool weekday = false}) =>
    '${d.day} ${_months[d.month - 1]}${weekday ? ' ${_days[d.weekday - 1]}' : ''}';

String trMonth(DateTime d) => '${_months[d.month - 1]} ${d.year}';

String trDayLabel(DateTime d, DateTime today) {
  final a = DateTime(d.year, d.month, d.day);
  final t = DateTime(today.year, today.month, today.day);
  final diff = a.difference(t).inDays;
  if (diff == 0) return 'Bugün';
  if (diff == 1) return 'Yarın';
  if (diff == -1) return 'Dün';
  return trDate(a);
}

String trRelative(DateTime d, DateTime now) {
  final m = now.difference(d).inMinutes;
  if (m < 1) return 'az önce';
  if (m < 60) return '$m dk önce';
  if (m < 1440) return '${m ~/ 60} sa önce';
  if (m < 2880) return 'dün';
  return trDate(d);
}
