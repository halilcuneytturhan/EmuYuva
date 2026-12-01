import 'package:emuyuva/app/providers.dart';
import 'package:emuyuva/app/router.dart';
import 'package:emuyuva/app/theme.dart';
import 'package:emuyuva/data/demo_repository.dart';
import 'package:emuyuva/data/local_store.dart';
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
}
