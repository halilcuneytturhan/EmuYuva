import 'package:drift/native.dart';
import 'package:emuyuva/app/providers.dart';
import 'package:emuyuva/app/router.dart';
import 'package:emuyuva/app/theme.dart';
import 'package:emuyuva/core/keyboard.dart';
import 'package:emuyuva/data/demo_repository.dart';
import 'package:emuyuva/data/local_store.dart';
import 'package:emuyuva/data/models.dart';
import 'package:emuyuva/data/task_order.dart';
import 'package:emuyuva/features/auth/auth_screen.dart';
import 'package:emuyuva/features/guides/templates.dart';
import 'package:emuyuva/features/tasks/tasks_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _h = DemoRepository.householdId;

class _Empty extends DemoRepository {
  @override
  Future<List<TaskItem>> tasks(String householdId, {DateTime? from, DateTime? to}) async => const [];
  @override
  Future<List<Guide>> guides(String householdId, {bool includeArchived = false, bool trash = false}) async => const [];
}

/// 1.1: biten işin yerinde kalması, sıralama, görev verme, soru-cevap adımları.
void main() {
  Future<ProviderContainer> pump(WidgetTester t, {Size size = const Size(390, 1400), double scale = 1, String route = '/home', DemoRepository? repo, Brightness b = Brightness.light}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final c = ProviderContainer(overrides: [
      localStoreProvider.overrideWithValue(LocalStore(NativeDatabase.memory())),
      connectivityProvider.overrideWith((ref) => Stream.value(true)),
      appModeProvider.overrideWithValue(AppMode.real),
      repoProvider.overrideWithValue(repo ?? DemoRepository()),
    ]);
    addTearDown(c.dispose);
    final router = c.read(routerProvider);
    await t.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
        child: MaterialApp.router(theme: buildTheme(b), routerConfig: router, builder: (_, child) => KeyboardDismisser(child: child!)),
      ),
    ));
    await t.pumpAndSettle();
    if (route != '/home') {
      router.push(route);
      await t.pumpAndSettle();
    }
    return c;
  }

  TaskItem task(String id, {int day = 1, int? order, TaskStatus status = TaskStatus.open, DateTime? completedAt}) => TaskItem(
      id: id, series: TaskSeries(id: 's$id', title: id, startsOn: DateTime(2027, 1, day), sortOrder: order), dueOn: DateTime(2027, 1, day), status: status, completedAt: completedAt);

  group('sıra', () {
    test('ortak sıra önce, sıralanmamış işler sonda ve tarihe göre', () {
      final l = [task('a', day: 5), task('b', day: 2), task('c', day: 9, order: 1)];
      expect(sortTasks(l).map((t) => t.id), ['c', 'b', 'a']);
    });
    test('kişisel sıra ortak sırayı kullanmaz', () {
      final l = [task('a', order: 1), task('b', order: 2)];
      expect(sortTasks(l, mine: ['sb', 'sa']).map((t) => t.id), ['b', 'a']);
      expect(sortTasks(l, mine: const []).map((t) => t.id), ['a', 'b']);
    });
    test('bir bölümü sıralamak ötekilerin yerini bozmaz', () {
      expect(mergeOrder(['a', 'x', 'b', 'y'], ['b', 'a']), ['b', 'x', 'a', 'y']);
      expect(mergeOrder(['a'], ['c', 'a', 'c']), ['c', 'a']);
    });
  });

  test('bugün biten iş listede kalır, dün biten kalmaz', () {
    final now = DateTime(2027, 1, 3, 22);
    final l = [
      task('bugun', status: TaskStatus.done, completedAt: DateTime(2027, 1, 3, 8)),
      task('dun', status: TaskStatus.done, completedAt: DateTime(2027, 1, 2, 23)),
      task('acik'),
    ];
    expect(filterTasks(l, TaskFilter.mine, null, now).map((t) => t.id), ['bugun', 'acik']);
  });

  test('şablon sorusu ve cevabı ayrılır, kullanıcının cümlesi bölünmez', () {
    for (final q in guideTemplates.expand((t) => t.steps)) {
      expect(splitStep(joinStep(q, ' cevap\n2. satır ')), (question: q, answer: 'cevap\n2. satır'));
      expect(joinStep(q, '  '), '');
    }
    expect(splitStep('Hangi odada? Antrede'), (question: 'Hangi odada?', answer: 'Antrede'));
    expect(splitStep('Hangi dolap / çekmece? Üst'), (question: 'Hangi dolap / çekmece?', answer: 'Üst'));
    expect(splitStep('Sabah 08.00 mama').question, isNull);
    expect(splitStep('Vanayı aç\nBekle').question, isNull);
  });

  testWidgets('tamamlanan iş yerinde kalır, bildirim çıkmaz, geri alınır', (t) async {
    await pump(t);
    final tile = find.widgetWithText(ListTile, "Pamuk'u besle").first;
    final before = t.getTopLeft(tile).dy;
    await t.tap(find.descendant(of: tile, matching: find.byIcon(Icons.radio_button_unchecked_rounded)));
    await t.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    expect(t.getTopLeft(tile).dy, before);
    final check = find.descendant(of: tile, matching: find.byIcon(Icons.check_circle_rounded));
    expect(check, findsOneWidget);
    expect(t.widget<Text>(find.descendant(of: tile, matching: find.text("Pamuk'u besle"))).style!.decoration, TextDecoration.lineThrough);
    await t.tap(check);
    await t.pumpAndSettle();
    expect(find.descendant(of: tile, matching: find.byIcon(Icons.radio_button_unchecked_rounded)), findsOneWidget);
  });

  testWidgets('Bugün sırası kişiye özel, Tüm işler sırası ortak kaydedilir', (t) async {
    final repo = DemoRepository();
    final c = await pump(t, repo: repo);
    Future<void> drag(Finder handle, double dy) async {
      final g = await t.startGesture(t.getCenter(handle));
      await t.pump(const Duration(milliseconds: 100));
      for (var i = 0; i < 10; i++) {
        await g.moveBy(Offset(0, dy / 10));
        await t.pump(const Duration(milliseconds: 30));
      }
      await g.up();
      await t.pumpAndSettle();
    }

    final tiles = find.byType(ListTile);
    final first = t.widget<Text>(find.descendant(of: tiles.at(0), matching: find.byType(Text)).first).data!;
    await drag(find.byIcon(Icons.drag_indicator_rounded).first, 100);
    expect(c.read(myTaskOrderProvider(_h)).value, isNotEmpty);
    expect((await repo.tasks(_h)).every((x) => x.series.sortOrder == null), isTrue);
    expect(t.widget<Text>(find.descendant(of: tiles.at(1), matching: find.byType(Text)).first).data, first);

    await t.tap(find.text('Tüm işleri gör'));
    await t.pumpAndSettle();
    final top = t.widget<Text>(find.descendant(of: tiles.at(0), matching: find.byType(Text)).first).data!;
    await drag(find.byIcon(Icons.drag_indicator_rounded).first, 100);
    expect((await repo.tasks(_h)).where((x) => x.series.sortOrder != null), isNotEmpty);
    expect(t.widget<Text>(find.descendant(of: tiles.at(1), matching: find.byType(Text)).first).data, top);
    expect(t.takeException(), isNull);
  });

  testWidgets('Ailem > Görev ver işi o kişiye ekler', (t) async {
    final repo = DemoRepository();
    await pump(t, repo: repo);
    await t.tap(find.bySemanticsLabel('Ailem, sekme 3 / 3'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(ListTile, 'Can (örnek)'));
    await t.pumpAndSettle();
    await t.tap(find.text('Görev ver'));
    await t.pumpAndSettle();
    await t.tap(find.text('Bulaşık'));
    await t.pumpAndSettle();
    expect((await repo.tasks(_h)).singleWhere((x) => x.series.title == 'Bulaşık').assigneeId, DemoRepository.can);
  });

  testWidgets('"Kim isterse" işi sahipsiz ekler', (t) async {
    final repo = DemoRepository();
    await pump(t, repo: repo);
    await t.tap(find.bySemanticsLabel('Yeni iş ekle'));
    await t.pumpAndSettle();
    await t.tap(find.text('Kim isterse').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Bulaşık'));
    await t.pumpAndSettle();
    expect((await repo.tasks(_h)).singleWhere((x) => x.series.title == 'Bulaşık').assigneeId, isNull);
  });

  testWidgets('şablon: soru etiket, alan boş; cevapsız sorular kaydedilmez', (t) async {
    final repo = DemoRepository();
    await pump(t, repo: repo, route: '/guide/new?template=pick');
    await t.tap(find.text('Evde bir şey nerede?'));
    await t.pumpAndSettle();
    expect(find.text('Hangi odada?'), findsOneWidget);
    final fields = find.byType(TextFormField);
    expect(t.widget<TextFormField>(fields.at(1)).controller!.text, '');
    // Başlıksız kaydedilmez.
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    expect(find.text('Bir başlık yaz'), findsOneWidget);
    await t.enterText(fields.at(0), 'Fener');
    await t.enterText(fields.at(1), 'Antrede');
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    expect((await repo.guides(_h)).singleWhere((g) => g.title == 'Fener').steps, ['Hangi odada?\nAntrede']);
    expect(find.text('Hangi odada?'), findsOneWidget);
    expect(find.text('Antrede'), findsOneWidget);
  });

  testWidgets('klavye boş yere dokununca ve kaydırınca kapanır', (t) async {
    await pump(t, route: '/guide/new', size: const Size(390, 500));
    bool typing() => t.testTextInput.isVisible;
    await t.tap(find.byType(TextFormField).first);
    await t.pumpAndSettle();
    expect(typing(), isTrue);
    await t.tap(find.text('ADIMLAR'));
    await t.pumpAndSettle();
    expect(typing(), isFalse);
    await t.tap(find.byType(TextFormField).first);
    await t.pumpAndSettle();
    expect(typing(), isTrue);
    await t.drag(find.text('ADIMLAR'), const Offset(0, -120));
    await t.pumpAndSettle();
    expect(typing(), isFalse);
  });

  for (final (name, size, scale, b) in [('küçük, büyük yazı', const Size(320, 568), 2.0, Brightness.dark), ('normal', const Size(390, 844), 1.0, Brightness.light)]) {
    testWidgets('yeni ekranlar taşmaz: $name', (t) async {
      await pump(t, size: size, scale: scale, b: b, repo: _Empty());
      expect(find.text('İlk işini ekle'), findsOneWidget);
      expect(t.takeException(), isNull);
      if (scale == 1) {
        final y = t.getCenter(find.text('İlk işini ekle')).dy;
        expect(y, inInclusiveRange(size.height * 0.35, size.height * 0.6));
      }
      await pump(t, size: size, scale: scale, b: b, route: '/guide/new');
      expect(t.takeException(), isNull);
      await pump(t, size: size, scale: scale, b: b, route: '/settings');
      expect(find.text('EmuYuva Aile'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(ProviderScope(
        child: MediaQuery(data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)), child: MaterialApp(theme: buildTheme(b), home: const AuthScreen())),
      ));
      await t.pump();
      expect(find.text('Tekrar hoş geldin'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
