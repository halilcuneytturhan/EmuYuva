import 'package:drift/native.dart';
import 'package:emuyuva/app/providers.dart';
import 'package:emuyuva/app/router.dart';
import 'package:emuyuva/app/theme.dart';
import 'package:emuyuva/data/demo_repository.dart';
import 'package:emuyuva/data/local_store.dart';
import 'package:emuyuva/data/models.dart';
import 'package:emuyuva/features/ads/ads.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeAds implements AdsGateway {
  _FakeAds({this.fill = true});
  final bool fill;
  int loads = 0, disposed = 0;

  @override
  Future<LoadedBanner?> loadBanner() async {
    loads++;
    return fill ? (size: const Size(320, 100), view: const ColoredBox(color: Colors.blue), dispose: () => disposed++) : null;
  }

  @override
  Future<bool> privacyOptionsRequired() async => false;
  @override
  Future<void> showPrivacyOptions() async {}
}

class _Repo extends DemoRepository {
  _Repo(this.plan);
  final String plan;
  @override
  Future<List<Household>> myHouseholds() async =>
      [Household(id: DemoRepository.householdId, name: 'Ev', timezone: 'Europe/Istanbul', ownerId: DemoRepository.me, myRole: MemberRole.owner, plan: plan)];
}

void main() {
  Future<void> pump(WidgetTester t, _FakeAds ads, {AppMode mode = AppMode.real, String plan = 'free', String route = '/home', Size size = const Size(390, 1600)}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final c = ProviderContainer(overrides: [
      localStoreProvider.overrideWithValue(LocalStore(NativeDatabase.memory())),
      connectivityProvider.overrideWith((ref) => Stream.value(true)),
      appModeProvider.overrideWithValue(mode),
      repoProvider.overrideWithValue(_Repo(plan)),
      adsGatewayProvider.overrideWithValue(ads),
    ]);
    addTearDown(c.dispose);
    final router = c.read(routerProvider);
    await t.pumpWidget(UncontrolledProviderScope(container: c, child: MaterialApp.router(theme: buildTheme(Brightness.light), routerConfig: router)));
    await t.pumpAndSettle();
    router.go(route);
    await t.pumpAndSettle();
  }

  for (final route in ['/home', '/guides', '/tasks', '/family']) {
    testWidgets('gerçek yuvada reklam görünür: $route', (t) async {
      await pump(t, _FakeAds(), route: route);
      expect(find.text('Reklam'), findsOneWidget);
    });
  }

  testWidgets('rehber detayının altında tek reklam vardır', (t) async {
    await pump(t, _FakeAds(), route: '/guides', size: const Size(390, 2200));
    await t.tap(find.text('Kombi basıncı düşerse'));
    await t.pumpAndSettle();
    expect(find.text('Bu bilgi güncel'), findsOneWidget);
    expect(find.text('Reklam'), findsOneWidget);
  });

  testWidgets('dar ekranda reklam taşmaz', (t) async {
    await pump(t, _FakeAds(), size: const Size(320, 1600));
    expect(find.text('Reklam'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('örnek yuvada reklam istenmez', (t) async {
    final ads = _FakeAds();
    await pump(t, ads, mode: AppMode.demo);
    expect(ads.loads, 0);
  });

  testWidgets('aile planında reklam istenmez', (t) async {
    final ads = _FakeAds();
    await pump(t, ads, plan: 'family');
    expect(ads.loads, 0);
  });

  testWidgets('reklam gelmezse boşluk kalmaz, ekran kapanınca reklam bırakılır', (t) async {
    await pump(t, _FakeAds(fill: false));
    expect(find.text('Reklam'), findsNothing);
    final ads = _FakeAds();
    await pump(t, ads);
    await t.pumpWidget(const SizedBox());
    expect(ads.disposed, ads.loads);
    expect(ads.loads, greaterThan(0));
  });
}
