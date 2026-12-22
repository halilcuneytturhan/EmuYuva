import 'package:emuyuva/core/turkish.dart';
import 'package:emuyuva/data/models.dart';
import 'package:emuyuva/data/recurrence.dart';
import 'package:emuyuva/features/guides/guides_screen.dart' show searchGuides;
import 'package:emuyuva/features/guides/relative_date.dart';
import 'package:emuyuva/features/guides/templates.dart';
import 'package:emuyuva/features/tasks/tasks_screen.dart';
import 'package:flutter_test/flutter_test.dart';

TaskSeries series(Recurrence r, {int? monthDay, List<int> weekdays = const [], DateTime? start}) =>
    TaskSeries(id: 's', title: 't', recurrence: r, monthDay: monthDay, weekdays: weekdays, startsOn: start ?? DateTime(2027, 1, 31));

void main() {
  test('büyük harf Türkçe kurala uyar', () {
    expect(trUpper('Cihaz'), 'CİHAZ');
    expect(trUpper('Sabitlenmiş ışık'), 'SABİTLENMİŞ IŞIK');
  });

  group('Tekrar kuralı (sunucudaki next_due ile aynı sonuçlar)', () {
    test('aylık 31: şubatta ayın son günü, martta 31', () {
      final s = series(Recurrence.monthly, monthDay: 31);
      expect(nextDue(s, DateTime(2027, 1, 31)), DateTime(2027, 2, 28));
      expect(nextDue(s, DateTime(2027, 2, 28)), DateTime(2027, 3, 31));
      expect(nextDue(s, DateTime(2028, 1, 31)), DateTime(2028, 2, 29)); // artık yıl
      expect(nextDue(s, DateTime(2027, 3, 31)), DateTime(2027, 4, 30));
    });
    test('aylık 29/30 aralık → ocak geçişi', () {
      expect(nextDue(series(Recurrence.monthly, monthDay: 30), DateTime(2026, 12, 30)), DateTime(2027, 1, 30));
    });
    test('seçili günler: Pzt → Perş → Pzt', () {
      final s = series(Recurrence.weekdays, weekdays: [1, 4]);
      expect(nextDue(s, DateTime(2026, 12, 7)), DateTime(2026, 12, 10));
      expect(nextDue(s, DateTime(2026, 12, 10)), DateTime(2026, 12, 14));
    });
    test('günlük, haftalık, tek sefer', () {
      expect(nextDue(series(Recurrence.daily), DateTime(2026, 12, 31)), DateTime(2027, 1, 1));
      expect(nextDue(series(Recurrence.weekly), DateTime(2026, 12, 28)), DateTime(2027, 1, 4));
      expect(nextDue(series(Recurrence.once), DateTime(2026, 12, 28)), isNull);
      expect(nextDue(series(Recurrence.weekdays), DateTime(2026, 12, 28)), isNull);
    });
    test('ay sonu kuralı kullanıcıya açıkça yazılır', () {
      expect(monthlyRuleText(31), contains('ayın son günü'));
      expect(monthlyRuleText(15), isNot(contains('son günü')));
    });
  });

  group('Türkçe arama', () {
    test('İ/ı/ş/ğ katlama', () {
      expect(trFold('İSTANBUL ŞOFBEN Işık'), 'istanbul sofben isik');
      expect(trContains('Şofben nerede?', 'SOFBEN'), isTrue);
      expect(trContains('Kapının ANAHTARI', 'kapinin anahtari'), isTrue);
      expect(trContains('Çamaşır makinesi', 'camasir'), isTrue);
    });
    test('rehber araması: metin, kategori, etiket', () {
      final gs = [
        const Guide(id: '1', householdId: 'h', title: 'Kombi basıncı', category: 'cihaz', tags: ['Kış'], steps: ['Gri musluğu aç']),
        const Guide(id: '2', householdId: 'h', title: 'Yedek anahtar', category: 'konum'),
      ];
      expect(searchGuides(gs, 'MUSLUG', null, null).map((g) => g.id), ['1']);
      expect(searchGuides(gs, '', 'konum', null).map((g) => g.id), ['2']);
      expect(searchGuides(gs, '', null, 'kis').map((g) => g.id), ['1']);
    });
  });

  group('İş filtreleri', () {
    final now = DateTime(2026, 12, 10, 12);
    TaskItem t(String id, int day, String? who, [TaskStatus st = TaskStatus.open]) =>
        TaskItem(id: id, series: series(Recurrence.once), dueOn: DateTime(2026, 12, day), assigneeId: who, status: st);
    final all = [t('bugün', 10, 'me'), t('geç', 8, 'me'), t('yarın', 11, 'o'), t('bitti', 9, 'me', TaskStatus.done)];
    test('bana ait / bugün / geciken / yaklaşan', () {
      expect(filterTasks(all, TaskFilter.mine, 'me', now).map((x) => x.id), ['bugün', 'geç']);
      expect(filterTasks(all, TaskFilter.today, 'me', now).map((x) => x.id), ['bugün']);
      expect(filterTasks(all, TaskFilter.overdue, 'me', now).map((x) => x.id), ['geç']);
      expect(filterTasks(all, TaskFilter.upcoming, 'me', now).map((x) => x.id), ['yarın']);
    });
  });

  group('Göreli tarih (yuva saat diliminde bugün)', () {
    final today = DateTime(2026, 12, 2); // Çarşamba
    test('tanınan ifadeler', () {
      expect(resolveRelativeDate('yarın', today), DateTime(2026, 12, 3));
      expect(resolveRelativeDate('cumartesi sabahı', today), DateTime(2026, 12, 5));
      expect(resolveRelativeDate('pazar', today), DateTime(2026, 12, 6));
      expect(resolveRelativeDate('pazartesi', today), DateTime(2026, 12, 7));
      expect(resolveRelativeDate('çarşamba', today), DateTime(2026, 12, 9)); // bugün değil, gelecek hafta
    });
    test('tanınmayan ifade tahmin edilmez', () {
      expect(resolveRelativeDate('bir ara', today), isNull);
      expect(resolveRelativeDate('', today), isNull);
    });
  });

  test('hassas bilgi uyarısı', () {
    expect(looksSensitive('Wi-Fi şifresi 1234'), isTrue);
    expect(looksSensitive('Kart: 4111 1111 1111 1111'), isTrue);
    expect(looksSensitive('Kombinin altındaki musluk'), isFalse);
  });
}
