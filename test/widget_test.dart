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
      for (final label in ['Rehberler, sekme 2 / 3', 'Ailem, sekme 3 / 3']) {
        await tester.tap(find.bySemanticsLabel(label));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(DemoRepository.householdId, isNotEmpty);
    });
  }

  testWidgets('örnek yuvadan üstteki düğmeyle çıkılır', (tester) async {
    await pump(tester, size: const Size(390, 844), scale: 1, b: Brightness.light);
    await tester.tap(find.text('Çık'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Örnek yuvadasın'), findsNothing);
    expect(find.byType(WelcomeScreen), findsOneWidget);
  });

  testWidgets('iki dokunuşla iş eklenir ve geri alınır', (tester) async {
    await pump(tester, size: const Size(390, 844), scale: 1, b: Brightness.light);
    await tester.tap(find.bySemanticsLabel('Yeni iş ekle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bulaşık'));
    await tester.pumpAndSettle();
    expect(find.text('İşe dokun, eklensin'), findsNothing);
    expect(find.widgetWithText(ListTile, 'Bulaşık'), findsOneWidget);
    await tester.tap(find.text('Geri al'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Bulaşık'), findsNothing);
  });

  testWidgets('ekleme bildirimi kendiliğinden kapanır', (tester) async {
    await pump(tester, size: const Size(390, 844), scale: 1, b: Brightness.light);
    await tester.tap(find.bySemanticsLabel('Yeni iş ekle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Market'));
    await tester.pumpAndSettle();
    expect(find.text('Geri al'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('Geri al'), findsNothing);
  });

  testWidgets('elle yazılan iş seçilen kişiye eklenir', (tester) async {
    await pump(tester, size: const Size(390, 844), scale: 1, b: Brightness.light);
    await tester.tap(find.bySemanticsLabel('Yeni iş ekle'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Can (örnek)'));
    await tester.enterText(find.byType(TextField), 'Camları sil');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    final tile = find.widgetWithText(ListTile, 'Camları sil');
    expect(tile, findsOneWidget);
    expect(find.descendant(of: tile, matching: find.textContaining('Can (örnek)')), findsOneWidget);
  });

  testWidgets('"+" sekmeye göre rehber ya da davet açar', (tester) async {
    await pump(tester, size: const Size(390, 844), scale: 1, b: Brightness.light);
    await tester.tap(find.bySemanticsLabel('Ailem, sekme 3 / 3'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Aileni davet et'));
    await tester.pumpAndSettle();
    expect(find.text('Davet kodunu oluştur'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Rehberler, sekme 2 / 3'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Rehber ekle'));
    await tester.pumpAndSettle();
    expect(find.text('Rehberler'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hızlı ekleme ve tüm işler küçük ekranda, büyük yazıda taşmaz', (tester) async {
    await pump(tester, size: const Size(320, 568), scale: 2, b: Brightness.dark);
    await tester.tap(find.bySemanticsLabel('Yeni iş ekle'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Tüm işleri gör'), 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Tüm işleri gör'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tüm işleri gör'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Tüm işler'), findsOneWidget);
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
