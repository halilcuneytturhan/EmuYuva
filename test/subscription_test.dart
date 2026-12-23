import 'dart:io';

import 'package:drift/native.dart';
import 'package:emuyuva/app/providers.dart';
import 'package:emuyuva/app/theme.dart';
import 'package:emuyuva/core/errors.dart';
import 'package:emuyuva/data/demo_repository.dart';
import 'package:emuyuva/data/local_store.dart';
import 'package:emuyuva/features/settings/settings_screens.dart';
import 'package:emuyuva/services/purchases.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

class _Repo extends DemoRepository {
  @override
  bool get isDemo => false;
}

class _Store extends PurchaseService {
  final bought = <String>[];
  @override
  Future<List<Package>> packages(String userId) async => const [
        Package(r'$rc_annual', PackageType.annual,
            StoreProduct('y', '', '', 449.99, '₺449,99', 'TRY', pricePerMonthString: '₺37,50'), PresentedOfferingContext('default', null, null)),
        Package(r'$rc_monthly', PackageType.monthly, StoreProduct('m', '', '', 49.99, '₺49,99', 'TRY'), PresentedOfferingContext('default', null, null)),
      ];
  @override
  Future<bool> buy(String userId, Package p) async {
    bought.add(p.storeProduct.identifier);
    return false;
  }
}

/// Gerçek [PurchaseService.buy]; yalnız RevenueCat kurulumu atlanır.
class _RealStore extends PurchaseService {
  @override
  Future<void> ensure(String userId) async {}
}

void main() {
  final shots = Platform.environment['EMU_SHOTS'] == '1';

  WidgetController.hitTestWarningShouldBeFatal = true;

  setUpAll(() async {
    if (!shots) return;
    for (final (family, files) in [
      ('Figtree', ['Figtree-400', 'Figtree-500', 'Figtree-600', 'Figtree-700', 'Figtree-800']),
      ('PlexMono', ['IBMPlexMono-500', 'IBMPlexMono-700']),
      ('Caveat', ['Caveat']),
      ('InterTight', ['InterTight-800', 'InterTight-900']),
    ]) {
      final l = FontLoader(family);
      for (final f in files) {
        l.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$f.ttf').readAsBytesSync())));
      }
      await l.load();
    }
    final root = Platform.environment['FLUTTER_ROOT'];
    final icons = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons.existsSync()) await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
  });

  Future<_Store> pump(WidgetTester tester, {Size size = const Size(390, 844), double scale = 1}) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = _Store();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        localStoreProvider.overrideWithValue(LocalStore(NativeDatabase.memory())),
        connectivityProvider.overrideWith((ref) => Stream.value(true)),
        appModeProvider.overrideWithValue(AppMode.real),
        repoProvider.overrideWithValue(_Repo()),
        purchaseServiceProvider.overrideWithValue(store),
      ],
      child: MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(Brightness.dark), home: const SubscriptionScreen()),
    ));
    await tester.pumpAndSettle();
    return store;
  }

  Future<void> buy(WidgetTester tester) async {
    await tester.scrollUntilVisible(find.text('Devam et'), 100, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('Devam et'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Devam et'));
    await tester.pumpAndSettle();
  }

  group('mağaza hatası', () {
    const channel = MethodChannel('purchases_flutter');
    const package = Package(r'$rc_monthly', PackageType.monthly, StoreProduct('m', '', '', 49.99, '₺49,99', 'TRY'), PresentedOfferingContext('default', null, null));

    void fail(PurchasesErrorCode code) {
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (_) async => throw PlatformException(code: '${code.index}', message: 'x'));
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }

    setUp(TestWidgetsFlutterBinding.ensureInitialized);

    test('vazgeçmek hata sayılmaz', () async {
      fail(PurchasesErrorCode.purchaseCancelledError);
      expect(await _RealStore().buy('u', package), isFalse);
    });

    test('nedeni ve kodu söyler', () async {
      fail(PurchasesErrorCode.storeProblemError);
      await expectLater(_RealStore().buy('u', package),
          throwsA(isA<AppError>().having((e) => e.message, 'mesaj', 'Satın alma tamamlanamadı. Biraz sonra tekrar dene. (RC2)')));
      fail(PurchasesErrorCode.productAlreadyPurchasedError);
      await expectLater(_RealStore().buy('u', package), throwsA(isA<AppError>().having((e) => e.code, 'kod', 'purchase_already_owned')));
      await expectLater(_RealStore().restore('u'), throwsA(isA<AppError>().having((e) => e.detail, 'detay', 'RC6')));
    });
  });

  testWidgets('yıllık seçili açılır, aylığa geçince aylık satın alınır', (tester) async {
    final store = await pump(tester);
    expect(find.text('₺449,99'), findsOneWidget);
    expect(find.text('₺49,99'), findsOneWidget);
    expect(find.text('Aylığa göre %25 tasarruf'), findsOneWidget);
    if (shots) await expectLater(find.byType(MaterialApp), matchesGoldenFile('screenshots/out/abonelik_yillik.png'));
    await buy(tester);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 1500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aylık'));
    await tester.pumpAndSettle();
    if (shots) await expectLater(find.byType(MaterialApp), matchesGoldenFile('screenshots/out/abonelik_aylik.png'));
    await buy(tester);
    expect(store.bought, ['y', 'm']);
  });

  testWidgets('kart kaydırılınca seçim değişir', (tester) async {
    final store = await pump(tester);
    await tester.drag(find.byType(PageView), const Offset(260, 0));
    await tester.pumpAndSettle();
    await buy(tester);
    expect(store.bought, ['m']);
  });

  testWidgets('küçük ekran ve büyük yazıda taşmaz', (tester) async {
    await pump(tester, size: const Size(320, 568), scale: 2);
    expect(tester.takeException(), isNull);
    await buy(tester);
    expect(tester.takeException(), isNull);
  });
}
