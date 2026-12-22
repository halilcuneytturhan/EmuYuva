@Tags(['screenshot'])
library;

import 'dart:io';

import 'package:drift/native.dart';
import 'package:emuyuva/app/providers.dart';
import 'package:emuyuva/app/router.dart';
import 'package:emuyuva/app/theme.dart';
import 'package:emuyuva/data/demo_repository.dart';
import 'package:emuyuva/data/local_store.dart';
import 'package:emuyuva/data/models.dart' show Household, Member, MemberRole;
import 'package:emuyuva/features/auth/welcome_screen.dart';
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

/// Mağaza görselleri gerçek yuvadaki görünümü gösterir: "örnek" bandı ve ekleri yok.
class _StoreRepository extends DemoRepository {
  @override
  Future<List<Member>> members(String householdId) async =>
      [for (final m in await super.members(householdId)) Member(userId: m.userId, name: m.userId == DemoRepository.me ? 'Deniz' : m.name.replaceAll(' (örnek)', ''), role: m.role)];
  @override
  Future<List<Household>> myHouseholds() async =>
      const [Household(id: DemoRepository.householdId, name: 'Bizim Ev', timezone: 'Europe/Istanbul', ownerId: DemoRepository.me, myRole: MemberRole.owner)];
}

void main() {
  setUpAll(_loadFonts);

  Future<void> shot(WidgetTester tester, String name, Brightness b, String route, {bool store = false}) async {
    // store: App Store 6.3" (1206x2622) boyutu; çerçeveyi tool/store_screenshots.py ekler
    tester.view.physicalSize = store ? const Size(1206, 2622) : const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = store ? 3 : 2;
    if (store) tester.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: [
      localStoreProvider.overrideWithValue(LocalStore(NativeDatabase.memory())),
      connectivityProvider.overrideWith((ref) => Stream.value(true)),
      if (store) ...[
        appModeProvider.overrideWithValue(AppMode.real),
        repoProvider.overrideWithValue(_StoreRepository()),
      ],
    ]);
    addTearDown(container.dispose);
    if (!store) container.read(demoModeProvider.notifier).set(true);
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

  for (final (n, r) in [('1_yuvam', '/home'), ('3_rehberler', '/guides'), ('4_ailem', '/family')]) {
    testWidgets('mağaza $n', (t) => shot(t, 'store_$n', Brightness.light, r, store: true));
  }

  testWidgets('mağaza 2_is_ekle', (t) async {
    await shot(t, 'store_1_yuvam', Brightness.light, '/home', store: true);
    await t.tap(find.bySemanticsLabel('Yeni iş ekle'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/store_2_is_ekle.png'));
  });

  testWidgets('splash', (tester) async {
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, home: SplashScreen(warmUp: () async {}, onFinished: () {})));
    await tester.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await tester.pump();
    for (final (name, ms) in [('30', 450), ('60', 450), ('100', 600)]) {
      await tester.pump(Duration(milliseconds: ms));
      await expectLater(find.byType(SplashScreen), matchesGoldenFile('out/splash_$name.png'));
    }
    await tester.pump(const Duration(seconds: 7));
  });

  testWidgets('giriş', (tester) async {
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(child: MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(Brightness.light), home: const WelcomeScreen())));
    await tester.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await tester.pumpAndSettle();
    await expectLater(find.byType(WelcomeScreen), matchesGoldenFile('out/welcome.png'));
  });

  testWidgets('hızlı ekle', (t) async {
    await shot(t, 'home_light', Brightness.light, '/home');
    await t.tap(find.bySemanticsLabel('Yeni iş ekle'));
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/quick_add.png'));
  });
}
