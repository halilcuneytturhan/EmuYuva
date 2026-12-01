import 'package:emuyuva/core/errors.dart';
import 'package:emuyuva/data/demo_repository.dart';
import 'package:emuyuva/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ana akışların istemci tarafı davranışı (örnek yuva deposu üzerinden).
/// Sunucu tarafı yetki/eşzamanlılık testleri supabase/tests/authz_test.sql içindedir.
void main() {
  late DemoRepository repo;
  setUp(() => repo = DemoRepository());

  test('özel rehber başka üyeye görünmez', () async {
    final guides = await repo.guides(DemoRepository.householdId);
    expect(guides.any((g) => g.title.contains('özel notu')), isFalse);
  });

  test('tamamlama tekrarlandığında aynı gerçekleşmeden iki tane oluşmaz', () async {
    final tasks = await repo.tasks(DemoRepository.householdId);
    final daily = tasks.firstWhere((t) => t.series.recurrence == Recurrence.daily);
    await repo.completeTask(daily.id);
    await repo.completeTask(daily.id);
    final after = (await repo.tasks(DemoRepository.householdId)).where((t) => t.series.id == daily.series.id).toList();
    expect(after.length, 2);
    expect(after.where((t) => t.status == TaskStatus.open).length, 1);
  });

  test('devir: kabul edilene kadar sorumlu korunur, ikinci yanıt reddedilir', () async {
    final hv = (await repo.handovers(DemoRepository.householdId)).single;
    final before = await repo.task(hv.occurrenceId);
    expect(before.assigneeId, DemoRepository.elif);
    await repo.respondHandover(hv.id, true);
    expect((await repo.task(hv.occurrenceId)).assigneeId, DemoRepository.me);
    expect(() => repo.respondHandover(hv.id, false), throwsA(isA<AppError>().having((e) => e.code, 'code', 'handover_resolved')));
  });

  test('aynı iş için ikinci bekleyen devir isteği engellenir', () async {
    final t = (await repo.tasks(DemoRepository.householdId)).firstWhere((t) => t.assigneeId == DemoRepository.me && !t.isClosed);
    await repo.requestHandover(t.id, DemoRepository.can, '');
    expect(() => repo.requestHandover(t.id, DemoRepository.elif, ''), throwsA(isA<AppError>()));
  });

  test('rehber sürüm çakışması sessizce ezilmez', () async {
    final g = (await repo.guides(DemoRepository.householdId)).first;
    await repo.saveGuide(g.copyWith(title: 'A'), expectedVersion: g.version);
    expect(() => repo.saveGuide(g.copyWith(title: 'B'), expectedVersion: g.version), throwsA(isA<AppError>().having((e) => e.isConflict, 'conflict', isTrue)));
  });

  test('prova geri bildirimi oluşturulur ve çözülür', () async {
    final g = (await repo.guides(DemoRepository.householdId)).first;
    await repo.submitFeedback(g.id, 'missing_step', 'Vana nerede?');
    final fb = (await repo.feedback(g.id)).firstWhere((f) => f.note == 'Vana nerede?');
    expect(fb.resolved, isFalse);
    await repo.resolveFeedback(fb.id);
    expect((await repo.feedback(g.id)).firstWhere((f) => f.id == fb.id).resolved, isTrue);
  });

  test('örnek yuvada yapay zekâ sahte sonuç döndürmez', () async {
    expect(() => repo.draftGuide('h', 'metin', 'k'), throwsA(isA<AppError>().having((e) => e.code, 'code', 'demo')));
  });

  test('silinen rehber geri alınabilir', () async {
    final g = (await repo.guides(DemoRepository.householdId)).first;
    await repo.setGuideFlags(g.id, deleted: true);
    expect((await repo.guides(DemoRepository.householdId)).any((x) => x.id == g.id), isFalse);
    await repo.setGuideFlags(g.id, deleted: false);
    expect((await repo.guides(DemoRepository.householdId)).any((x) => x.id == g.id), isTrue);
  });
}
