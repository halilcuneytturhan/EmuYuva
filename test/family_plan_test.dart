import 'dart:math' as math;

import 'package:drift/native.dart';
import 'package:emuyuva/app/providers.dart';
import 'package:emuyuva/app/router.dart';
import 'package:emuyuva/app/theme.dart';
import 'package:emuyuva/data/demo_repository.dart';
import 'package:emuyuva/data/local_store.dart';
import 'package:emuyuva/data/models.dart';
import 'package:emuyuva/features/family/summary_screen.dart';
import 'package:emuyuva/services/home_widget.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Repo extends DemoRepository {
  _Repo(this.plan, {this.role = MemberRole.owner});
  final String plan;
  final MemberRole role;
  String? saved;
  @override
  Future<void> setHouseholdColor(String householdId, String? color) async => saved = color;
  @override
  Future<List<Household>> myHouseholds() async =>
      [Household(id: DemoRepository.householdId, name: 'Bizim Ev', timezone: 'Europe/Istanbul', ownerId: DemoRepository.me, myRole: role, plan: plan, color: saved)];
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

/// Aile planı: aylık özet, yuva rengi, ana ekran widget'ının verisi.
void main() {
  Future<ProviderContainer> pump(WidgetTester t, _Repo repo, String route, {Size size = const Size(390, 1600), double scale = 1}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final c = ProviderContainer(overrides: [
      localStoreProvider.overrideWithValue(LocalStore(NativeDatabase.memory())),
      connectivityProvider.overrideWith((ref) => Stream.value(true)),
      appModeProvider.overrideWithValue(AppMode.real),
      planPromoProvider.overrideWithValue(repo.plan == 'free'),
      repoProvider.overrideWithValue(repo),
    ]);
    addTearDown(c.dispose);
    final router = c.read(routerProvider);
    await t.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: Consumer(
        builder: (_, ref, _) => MediaQuery(
          data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
          child: MaterialApp.router(theme: buildTheme(Brightness.light, ref.watch(houseColorProvider)), routerConfig: router),
        ),
      ),
    ));
    await t.pumpAndSettle();
    route == '/family' ? router.go(route) : router.push(route);
    await t.pumpAndSettle();
    return c;
  }

  test('özet kişilere ve işlere göre toplar', () {
    final s = summarize([
      (userId: 'a', title: 'Market'),
      (userId: 'b', title: 'Çöp'),
      (userId: 'b', title: 'Bulaşık'),
      (userId: 'b', title: 'Çöp'),
      (userId: null, title: 'Market'),
    ]);
    expect(s.first.userId, 'b');
    expect(s.first.total, 3);
    expect(s.first.titles, [('Çöp', 2), ('Bulaşık', 1)]);
    expect(s.map((m) => m.total), [3, 1, 1]);
  });

  test('her yuva renginde yazılar okunur (en az 4.5:1)', () {
    for (final h in HouseColor.values) {
      for (final b in Brightness.values) {
        final c = EmuColors.of(b, h);
        for (final (what, x, y) in [
          ('etiket/sayfa', c.label, c.page), ('etiket/kart', c.label, c.surface), ('düğme', c.onButton, c.button),
          ('numara', Brand.cream, c.strong), ('bant üst', c.band.onColor, c.band.top), ('bant alt', c.band.onColor, c.band.bottom),
        ]) {
          expect(_contrast(x, y), greaterThanOrEqualTo(4.5), reason: '${h.name} ${b.name} $what');
        }
      }
      expect(HouseColor.parse(h.wire), h);
    }
    expect(HouseColor.parse('bilinmeyen'), HouseColor.bordo);
  });

  test('widget verisi: benim ve sahipsiz açık işler; ücretsiz planda iş adı yok', () {
    final today = DateTime(2027, 1, 10);
    TaskItem task(String id, int day, String? who, [TaskStatus s = TaskStatus.open]) =>
        TaskItem(id: id, series: TaskSeries(id: id, title: id, startsOn: today), dueOn: DateTime(2027, 1, day), assigneeId: who, status: s);
    final tasks = [task('gecikmis', 8, 'ben'), task('sahipsiz', 10, null), task('baskasinin', 10, 'can'), task('biten', 10, 'ben', TaskStatus.done), task('uzak', 17, 'ben'), task('yarin', 11, 'ben')];
    Map<String, dynamic> of(String plan) => widgetPayload(
        household: Household(id: 'h', name: 'x', timezone: 'Europe/Istanbul', ownerId: 'ben', plan: plan, color: 'gece'), tasks: tasks, me: 'ben', today: today);
    final p = of('family');
    expect((p['tasks'] as List).map((t) => t['title']), ['gecikmis', 'sahipsiz', 'yarin']);
    expect((p['tasks'] as List).first, {'title': 'gecikmis', 'due': '2027-01-08', 'anyone': false});
    expect(p['bottom'], '10294b');
    expect(of('free'), {'state': 'locked', 'tasks': <Object>[]});
  });

  testWidgets('aile planında özet açılır, aylar gezilir', (t) async {
    await pump(t, _Repo('family'), '/family');
    await t.tap(find.text('Bu ay kim ne yaptı?'));
    await t.pumpAndSettle();
    expect(find.text('iş tamamlandı'), findsOneWidget);
    expect(find.text('Yemek yap'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await t.tap(find.byTooltip('Önceki ay'));
      await t.pumpAndSettle();
    }
    expect(find.text('Bu ay tamamlanan iş yok'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('ücretsiz planda özet ve renk aile planına götürür, renk değişmez', (t) async {
    final repo = _Repo('free');
    await pump(t, repo, '/family');
    expect(find.text('Aylık özet Aile planında'), findsOneWidget);
    await t.tap(find.text('Bu ay kim ne yaptı?'));
    await t.pumpAndSettle();
    expect(find.text('Yuvadaki herkes için daha fazla alan, sıfır reklam.'), findsOneWidget);
    await pump(t, repo, '/settings');
    await t.tap(find.text('Yuva rengi'));
    await t.pumpAndSettle();
    await t.tap(find.text('Mor'));
    await t.pumpAndSettle();
    expect(repo.saved, isNull);
    expect(find.text('Yuvadaki herkes için daha fazla alan, sıfır reklam.'), findsOneWidget);
  });

  testWidgets('aile planında renk bütün uygulamaya uygulanır', (t) async {
    final repo = _Repo('family');
    final c = await pump(t, repo, '/settings');
    await t.tap(find.text('Yuva rengi'));
    await t.pumpAndSettle();
    await t.tap(find.text('Gece mavisi'));
    await t.pumpAndSettle();
    expect(repo.saved, 'gece');
    expect(c.read(houseColorProvider), HouseColor.gece);
    expect(Theme.of(t.element(find.byType(Scaffold).first)).extension<EmuColors>()!.button, HouseColor.gece.deep);
  });

  testWidgets('plan bitince kayıtlı renk uygulanmaz; üye renk satırını görmez', (t) async {
    final repo = _Repo('free', role: MemberRole.member)..saved = 'mor';
    final c = await pump(t, repo, '/settings');
    expect(c.read(houseColorProvider), HouseColor.bordo);
    expect(find.text('Yuva rengi'), findsNothing);
  });

  for (final route in ['/summary', '/settings', '/settings/subscription', '/family']) {
    testWidgets('küçük ekranda büyük yazıyla taşmaz: $route', (t) async {
      await pump(t, _Repo('family'), route, size: const Size(320, 568), scale: 2);
      expect(t.takeException(), isNull);
      if (route == '/settings') {
        await t.scrollUntilVisible(find.text('Yuva rengi'), 200, scrollable: find.byType(Scrollable).first);
        await t.ensureVisible(find.text('Yuva rengi'));
        await t.pumpAndSettle();
        await t.tap(find.text('Yuva rengi'));
        await t.pumpAndSettle();
        expect(find.text('Petrol'), findsOneWidget);
        expect(t.takeException(), isNull);
      }
    });
  }
}
