import 'package:drift/native.dart';
import 'package:emuyuva/app/providers.dart';
import 'package:emuyuva/app/router.dart';
import 'package:emuyuva/app/theme.dart';
import 'package:emuyuva/core/errors.dart';
import 'package:emuyuva/data/demo_repository.dart';
import 'package:emuyuva/data/local_store.dart';
import 'package:emuyuva/data/models.dart';
import 'package:emuyuva/features/auth/account.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Sunucusuz hesap akışı: oturum ve yuva bellekte tutulur.
class _World {
  AppMode mode = AppMode.signedOut;
  AccountInfo? account;
  bool guestDisabled = false, failCreate = false, limit = false, stale = false;
  bool cancel = false, appleUsed = false, appleNew = false;
  final names = <String>[], created = <String>[], log = <String>[];
}

class _Service extends AccountService {
  const _Service(this.w);
  final _World w;
  @override
  Future<void> signInAsGuest(String name) async {
    if (w.guestDisabled) throw const GuestDisabled();
    w
      ..names.add(name)
      ..mode = AppMode.real
      ..account = (guest: true, email: null);
  }

  @override
  Future<AppleToken?> appleToken() async => w.cancel ? null : (idToken: 'jeton', nonce: 'n');
  @override
  Future<void> linkApple(AppleToken t) async {
    if (w.appleUsed) throw const AppleAlreadyUsed();
    w.account = (guest: false, email: 'z@example.com');
  }

  @override
  Future<bool> signInWithApple(AppleToken t) async {
    w
      ..log.add('giriş')
      ..mode = AppMode.real
      ..account = (guest: false, email: 'z@example.com');
    return w.appleNew;
  }

  @override
  Future<void> setName(String name) async => w.names.add(name);
}

class _Repo extends DemoRepository {
  _Repo(this.w);
  final _World w;
  @override
  Future<void> deleteAccount({List<String> deleteHouseholds = const []}) async {
    w.log.add('silme');
    await Future<void>.delayed(const Duration(seconds: 2));
  }

  @override
  Future<List<Household>> myHouseholds() async => w.created.isEmpty || w.stale ? [] : super.myHouseholds();
  @override
  Future<String> createHousehold(String name, String timezone) async {
    if (w.failCreate) throw Exception('ağ');
    if (w.limit) throw const AppError('limit_households');
    w.created.add(name);
    return DemoRepository.householdId;
  }

  @override
  Future<({String householdName, int memberCount, MemberRole role, bool alreadyMember})> previewInvite(String code) async =>
      (householdName: 'Dede Evi', memberCount: 2, role: MemberRole.member, alreadyMember: false);
}

void main() {
  Future<ProviderContainer> pump(WidgetTester tester, _World w, {Size size = const Size(390, 844), double scale = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _Repo(w);
    final c = ProviderContainer(overrides: [
      localStoreProvider.overrideWithValue(LocalStore(NativeDatabase.memory())),
      connectivityProvider.overrideWith((ref) => Stream.value(true)),
      appModeProvider.overrideWith((ref) => w.mode),
      accountProvider.overrideWith((ref) => w.account),
      accountServiceProvider.overrideWithValue(_Service(w)),
      repoProvider.overrideWithValue(repo),
      appleSupportedProvider.overrideWithValue(true),
      clearDeviceDataProvider.overrideWithValue(() async => w.log.add('temizlik')),
    ]);
    addTearDown(c.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
        child: MaterialApp.router(theme: buildTheme(Brightness.light), routerConfig: c.read(routerProvider)),
      ),
    ));
    await tester.pumpAndSettle();
    return c;
  }

  Future<void> start(WidgetTester tester, {String name = 'Zeynep'}) async {
    await tester.enterText(find.byType(TextFormField), name);
    await tester.tap(find.text('Yuvamı aç'));
    await tester.pump(const Duration(seconds: 3)); // saat dilimi eklentisi testte yok
    await tester.pumpAndSettle();
  }

  testWidgets('hesap silme sürerken ikinci dokunuş yeni istek atmaz', (tester) async {
    final w = _World()
      ..mode = AppMode.real
      ..account = (guest: true, email: null)
      ..created.add('Bizim Ev');
    final c = await pump(tester, w);
    c.read(routerProvider).go('/settings/delete-account');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sonuçları anladım; bu işlem geri alınamaz.'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Hesabımı kalıcı olarak sil'));
    await tester.pumpAndSettle();
    final button = tester.getCenter(find.text('Hesabımı kalıcı olarak sil'));
    await tester.tapAt(button);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tapAt(button);
    w.mode = AppMode.signedOut;
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(w.log, ['silme', 'temizlik']);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('hesapsız başla: ad yaz, yuva açılır', (tester) async {
    final w = _World();
    final c = await pump(tester, w);
    c.read(routerProvider).push('/start');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yuvamı aç'));
    await tester.pumpAndSettle();
    expect(find.text('Adını yaz'), findsOneWidget);
    expect(w.names, isEmpty);
    await start(tester);
    expect(w.names, ['Zeynep']);
    expect(w.created, ['Bizim Ev']);
    expect(find.text('Yuvam'), findsWidgets);
    // Hesapsız ve kaybedecek işi var: kaydetme önerilir.
    await tester.scrollUntilVisible(find.text('Yuvanı kaydet'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Yuvanı kaydet'), findsOneWidget);
  });

  testWidgets('yuva açılamazsa tekrar denemede ikinci hesap açılmaz', (tester) async {
    final w = _World()..failCreate = true;
    final c = await pump(tester, w);
    c.read(routerProvider).push('/start');
    await tester.pumpAndSettle();
    await start(tester);
    expect(find.text('Yuvamı aç'), findsOneWidget);
    w.failCreate = false;
    await start(tester);
    expect(w.names.length, 1);
    expect(w.created.length, 1);
  });

  testWidgets('yuva zaten varsa ama liste eski kaldıysa var olan yuva açılır', (tester) async {
    final w = _World()
      ..mode = AppMode.real
      ..limit = true
      ..stale = true
      ..created.add('Bizim Ev');
    final c = await pump(tester, w);
    expect(find.text('Yuvanı hazırlayalım'), findsOneWidget);
    c.read(routerProvider).push('/create');
    await tester.pumpAndSettle();
    // Liste hâlâ boşsa hata gösterilir, ekranda kalınır.
    await tester.tap(find.text('Yuvamı aç'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Oluşturabileceğin yuva sayısına'), findsOneWidget);
    w.stale = false;
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yuvamı aç'));
    await tester.pumpAndSettle();
    expect(find.text('Yuvanın adı ne olsun?'), findsNothing);
    expect(find.text('Yuvam'), findsWidgets);
    expect(w.created.length, 1);
  });

  testWidgets('kurulum ekranından çıkarken hesapsız kullanıcı uyarılır', (tester) async {
    final w = _World()
      ..mode = AppMode.real
      ..account = (guest: true, email: null);
    await pump(tester, w);
    await tester.tap(find.text('Çıkış yap'));
    await tester.pumpAndSettle();
    expect(find.text('Yuvan kaybolacak'), findsOneWidget);
  });

  testWidgets('sunucuda kapalıysa Apple ile hesap ekranına geçer', (tester) async {
    final c = await pump(tester, _World()..guestDisabled = true);
    c.read(routerProvider).push('/start');
    await tester.pumpAndSettle();
    await start(tester);
    expect(find.text('Hesabını aç'), findsOneWidget);
  });

  testWidgets('davetle katılım hesapsız çalışır', (tester) async {
    final w = _World();
    final c = await pump(tester, w);
    c.read(routerProvider).go('/join?code=ABCDE12345');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Dede');
    await tester.tap(find.text('Devam'));
    await tester.pumpAndSettle();
    expect(w.names, ['Dede']);
    expect(find.text('Dede Evi'), findsOneWidget);
  });

  _World guest() => _World()
    ..mode = AppMode.real
    ..created.add('Bizim Ev')
    ..account = (guest: true, email: null);

  Future<void> tapApple(WidgetTester tester) async {
    await tester.tap(find.text('Apple ile devam et'));
    await tester.pumpAndSettle();
  }

  testWidgets('yuvayı Apple ile kaydet: tek dokunuş, yuva yerinde kalır', (tester) async {
    final w = guest();
    final c = await pump(tester, w);
    c.read(routerProvider).push('/settings/save-account');
    await tester.pumpAndSettle();
    await tapApple(tester);
    expect(w.account!.guest, isFalse);
    expect(w.log, isEmpty);
    expect(find.textContaining('Yuvan kaydedildi'), findsOneWidget);
  });

  testWidgets('Apple penceresinden vazgeçilirse hiçbir şey değişmez', (tester) async {
    final w = guest()..cancel = true;
    final c = await pump(tester, w);
    c.read(routerProvider).push('/settings/save-account');
    await tester.pumpAndSettle();
    await tapApple(tester);
    expect(w.account!.guest, isTrue);
    expect(find.text('Yuvanı kaydet'), findsOneWidget);
  });

  testWidgets('Apple hesabı kayıtlıysa önce sorulur, sonra o hesaba geçilir', (tester) async {
    final w = guest()..appleUsed = true;
    final c = await pump(tester, w);
    c.read(routerProvider).push('/settings/save-account');
    await tester.pumpAndSettle();
    // Pencere açıkken arkadaki bekleme simgesi döner; ekran durulmaz.
    Future<void> openDialog() async {
      await tester.tap(find.text('Apple ile devam et'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    await openDialog();
    await tester.tap(find.text('Vazgeç'));
    await tester.pumpAndSettle();
    expect(w.log, isEmpty);
    expect(w.account!.guest, isTrue);
    await openDialog();
    await tester.tap(find.text('O hesaba geç'));
    await tester.pumpAndSettle();
    expect(w.log, ['temizlik', 'giriş']);
    expect(find.text('Yuvam'), findsWidgets);
  });

  testWidgets('Apple ile giriş: kayıtlı yuva açılır', (tester) async {
    final w = _World()..created.add('Bizim Ev');
    final c = await pump(tester, w);
    c.read(routerProvider).push('/auth');
    await tester.pumpAndSettle();
    await tapApple(tester);
    expect(find.text('Yuvam'), findsWidgets);
  });

  testWidgets('Apple hesabında yuva yoksa ad sorulur ve yuva açılır', (tester) async {
    final w = _World()..appleNew = true;
    final c = await pump(tester, w);
    c.read(routerProvider).push('/auth');
    await tester.pumpAndSettle();
    await tapApple(tester);
    expect(find.text('Adın ne?'), findsOneWidget);
    await start(tester);
    expect(w.names, ['Zeynep']);
    expect(w.created, ['Bizim Ev']);
    expect(find.text('Yuvam'), findsWidgets);
  });

  testWidgets('hesapsız çıkışta yuvanın kaybolacağı söylenir', (tester) async {
    final w = _World()
      ..mode = AppMode.real
      ..created.add('Bizim Ev')
      ..account = (guest: true, email: null);
    final c = await pump(tester, w);
    c.read(routerProvider).push('/settings');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Oturumu kapat'), 200, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Oturumu kapat'));
    await tester.pumpAndSettle();
    expect(find.text('Yuvan kaybolacak'), findsOneWidget);
    await tester.tap(find.text('Vazgeç'));
    await tester.pumpAndSettle();
    expect(find.text('Profil ve ayarlar'), findsOneWidget);
  });

  for (final route in ['/start', '/join', '/auth']) {
    testWidgets('$route küçük ekranda, büyük yazıda taşmaz', (tester) async {
      final c = await pump(tester, _World(), size: const Size(320, 568), scale: 2);
      c.read(routerProvider).go(route);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
