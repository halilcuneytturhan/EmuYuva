import 'package:emuyuva/app/providers.dart';
import 'package:emuyuva/app/router.dart';
import 'package:emuyuva/app/theme.dart';
import 'package:emuyuva/data/demo_repository.dart';
import 'package:emuyuva/data/local_store.dart';
import 'package:emuyuva/data/models.dart';
import 'package:emuyuva/features/auth/welcome_screen.dart';
import 'package:emuyuva/features/splash/splash_screen.dart';
import 'package:emuyuva/features/tasks/quick_add_sheet.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Küçük ekran + büyük yazı + koyu tema: hiçbir sekmede taşma olmamalı.
void main() {
  Future<void> pump(WidgetTester tester, {required Size size, required double scale, required Brightness b}) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: [
      localStoreProvider.overrideWithValue(LocalStore(NativeDatabase.memory())),
      connectivityProvider.overrideWith((ref) => Stream.value(true)),
    ]);
    addTearDown(container.dispose);
    container.read(demoModeProvider.notifier).set(true);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
        child: MaterialApp.router(theme: buildTheme(b), routerConfig: container.read(routerProvider)),
      ),
    ));
    await tester.pumpAndSettle();
  }

  for (final (name, size, scale, b) in [
    ('küçük ekran, büyük yazı, koyu', const Size(320, 568), 2.0, Brightness.dark),
    ('normal ekran, açık', const Size(390, 844), 1.0, Brightness.light),
  ]) {
    testWidgets('örnek yuva sekmeleri taşmadan açılır: $name', (tester) async {
      await pump(tester, size: size, scale: scale, b: b);
      expect(find.text('Yuvam'), findsWidgets);
      expect(find.textContaining('Örnek yuvadasın'), findsOneWidget);
      for (final label in ['Rehberler, sekme 2 / 4', 'İşler, sekme 3 / 4', 'Ailem, sekme 4 / 4']) {
        await tester.tap(find.bySemanticsLabel(label));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(DemoRepository.householdId, isNotEmpty);
    });
  }

  testWidgets('üç dokunuşla iş eklenir: + → iş → Ekle', (tester) async {
    await pump(tester, size: const Size(390, 844), scale: 1, b: Brightness.light);
    await tester.tap(find.bySemanticsLabel('Yeni iş ekle'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Bulaşık'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Ekle'));
    await tester.pumpAndSettle();
    expect(find.text('Ne yapılacak?'), findsNothing);
    expect(find.widgetWithText(ListTile, 'Bulaşık'), findsOneWidget);
    expect(find.textContaining('Bulaşık eklendi'), findsOneWidget);
  });

  testWidgets('hızlı ekleme küçük ekranda ve büyük yazıda taşmaz', (tester) async {
    await pump(tester, size: const Size(320, 568), scale: 2, b: Brightness.dark);
    await tester.tap(find.bySemanticsLabel('Yeni iş ekle'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // İş seçilmeden eklenemez.
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Ekle')).onPressed, isNull);
  });

  test('hızlı seçim iş düzenine doğru çevrilir', () {
    final now = DateTime(2026, 12, 31, 23, 30);
    expect(quickSeries(' Market ', QuickWhen.tomorrow, 'a', now).startsOn, DateTime(2027));
    expect(quickSeries(' Market ', QuickWhen.tomorrow, 'a', now).title, 'Market');
    expect(quickSeries('x', QuickWhen.daily, null, now).recurrence, Recurrence.daily);
    expect(quickSeries('x', QuickWhen.weekly, null, now).recurrence, Recurrence.weekly);
    expect(quickSeries('x', QuickWhen.today, null, now).startsOn, DateTime(2026, 12, 31));
  });

  for (final (size, scale) in [(const Size(320, 568), 2.0), (const Size(390, 844), 1.0)]) {
    testWidgets('giriş ekranı taşmaz: $size x$scale', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        child: MediaQuery(
          data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
          child: MaterialApp(theme: buildTheme(Brightness.light), home: const WelcomeScreen()),
        ),
      ));
      expect(tester.takeException(), isNull);
      expect(find.text('Başla'), findsOneWidget);
    });
  }

  testWidgets('açılış, animasyon ve hazırlık bitince bir kez geçer', (tester) async {
    var finished = 0;
    await tester.pumpWidget(MaterialApp(
      home: SplashScreen(warmUp: () => Future.delayed(const Duration(seconds: 2)), onFinished: () => finished++),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1600));
    expect(finished, 0);
    await tester.pump(const Duration(milliseconds: 500));
    expect(finished, 1);
    await tester.pump(const Duration(seconds: 6));
    expect(finished, 1);
  });
}
