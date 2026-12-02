@Tags(['screenshot'])
library;

import 'dart:io';

import 'package:drift/native.dart';
import 'package:emuyuva/app/providers.dart';
import 'package:emuyuva/app/router.dart';
import 'package:emuyuva/app/theme.dart';
import 'package:emuyuva/data/local_store.dart';
import 'package:emuyuva/features/splash/splash_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Tasarım kontrolü için ekran görüntüsü üretir (CI'da çalışmaz):
/// flutter test --tags screenshot --update-goldens test/screenshots
Future<void> _loadFonts() async {
  for (final (family, files) in [
    ('Figtree', ['Figtree-400', 'Figtree-500', 'Figtree-600', 'Figtree-700', 'Figtree-800']),
    ('InterTight', ['InterTight-800', 'InterTight-900']),
    ('PlexMono', ['IBMPlexMono-500', 'IBMPlexMono-700']),
  ]) {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$f.ttf').readAsBytesSync())));
    }
    await loader.load();
  }
  final icons = FontLoader('MaterialIcons');
  final iconPath = '${Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
  if (File(iconPath).existsSync()) {
    icons.addFont(Future.value(ByteData.sublistView(File(iconPath).readAsBytesSync())));
    await icons.load();
  }
}

void main() {
  setUpAll(_loadFonts);

  Future<void> shot(WidgetTester tester, String name, Brightness b, String route, {bool store = false}) async {
    // store: App Store 6.9" (1290x2796) boyutu
    tester.view.physicalSize = store ? const Size(1290, 2796) : const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = store ? 3 : 2;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: [
      localStoreProvider.overrideWithValue(LocalStore(NativeDatabase.memory())),
      connectivityProvider.overrideWith((ref) => Stream.value(true)),
    ]);
    addTearDown(container.dispose);
    container.read(demoModeProvider.notifier).set(true);
    final router = container.read(routerProvider);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(debugShowCheckedModeBanner: false, theme: buildTheme(b), routerConfig: router),
    ));
    await tester.pumpAndSettle();
    router.go(route);
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name.png'));
  }

  testWidgets('yuvam açık', (t) => shot(t, 'home_light', Brightness.light, '/home'));
  testWidgets('yuvam koyu', (t) => shot(t, 'home_dark', Brightness.dark, '/home'));
  testWidgets('rehberler', (t) => shot(t, 'guides', Brightness.light, '/guides'));
  testWidgets('işler', (t) => shot(t, 'tasks', Brightness.light, '/tasks'));

  for (final (n, r) in [('1_yuvam', '/home'), ('2_rehberler', '/guides'), ('3_isler', '/tasks'), ('4_ailem', '/family')]) {
    testWidgets('mağaza $n', (t) => shot(t, 'store_$n', Brightness.light, r, store: true));
  }

  testWidgets('splash', (tester) async {
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, home: SplashScreen(warmUp: () async {}, onFinished: () {})));
    for (final f in [0.2, 0.5, 1.0]) {
      await tester.pump(Duration(milliseconds: (2400 * (f == 0.2 ? 0.2 : f == 0.5 ? 0.3 : 0.5)).round()));
      await tester.runAsync(() async {
        for (final e in find.byType(Image).evaluate()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await tester.pump();
      await expectLater(find.byType(SplashScreen), matchesGoldenFile('out/splash_${(f * 100).round()}.png'));
    }
    await tester.pump(const Duration(seconds: 7));
  });
}
