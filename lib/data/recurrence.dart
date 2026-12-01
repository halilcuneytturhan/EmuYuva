import 'models.dart';

/// Sunucudaki `next_due` fonksiyonunun Dart karşılığı. Demo modu ve
/// önizlemeler bunu kullanır; iki tarafın aynı sonucu verdiği testlerle
/// doğrulanır.
DateTime? nextDue(TaskSeries s, DateTime after) {
  final a = dateOnly(after);
  switch (s.recurrence) {
    case Recurrence.once:
      return null;
    case Recurrence.daily:
      return a.add(const Duration(days: 1));
    case Recurrence.weekly:
      return DateTime(a.year, a.month, a.day + 7);
    case Recurrence.weekdays:
      if (s.weekdays.isEmpty) return null;
      for (var i = 1; i <= 7; i++) {
        final d = DateTime(a.year, a.month, a.day + i);
        if (s.weekdays.contains(d.weekday)) return d;
      }
      return null;
    case Recurrence.monthly:
      final target = s.monthDay ?? s.startsOn.day;
      final lastDay = DateTime(a.year, a.month + 2, 0).day;
      return DateTime(a.year, a.month + 1, target > lastDay ? lastDay : target);
  }
}

const weekdayShort = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];

String recurrenceLabel(TaskSeries s) => switch (s.recurrence) {
      Recurrence.once => 'Tek sefer',
      Recurrence.daily => 'Her gün',
      Recurrence.weekly => 'Her hafta',
      Recurrence.weekdays => s.weekdays.isEmpty ? 'Seçili günler' : ([...s.weekdays]..sort()).map((d) => weekdayShort[d - 1]).join(', '),
      Recurrence.monthly => monthlyRuleText(s.monthDay ?? s.startsOn.day),
    };

/// Ay sonu kuralını kullanıcıya açıkça anlatır.
String monthlyRuleText(int day) =>
    day >= 29 ? 'Her ayın $day. günü (o ay daha kısaysa ayın son günü)' : 'Her ayın $day. günü';
