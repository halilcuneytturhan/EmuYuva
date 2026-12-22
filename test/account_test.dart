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
  final names = <String>[], created = <String>[];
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
      ..account = (guest: true, needsPassword: false, email: null, pendingEmail: null);
  }

  @override
  Future<void> addEmail(String email) async => w.account = (guest: true, needsPassword: false, email: null, pendingEmail: email);
  @override
  Future<void> refresh() async => w.account = (guest: false, needsPassword: true, email: w.account!.pendingEmail, pendingEmail: null);
  @override
  Future<void> setPassword(String password) async => w.account = (guest: false, needsPassword: false, email: w.account!.email, pendingEmail: null);
}

class _Repo extends DemoRepository {
  _Repo(this.w);
  final _World w;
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
      ..account = (guest: true, needsPassword: false, email: null, pendingEmail: null);
    await pump(tester, w);
    await tester.tap(find.text('Çıkış yap'));
    await tester.pumpAndSettle();
    expect(find.text('Yuvan kaybolacak'), findsOneWidget);
  });

  testWidgets('sunucuda kapalıysa e-postayla kayıt ekranına geçer', (tester) async {
    final c = await pump(tester, _World()..guestDisabled = true);
    c.read(routerProvider).push('/start');
    await tester.pumpAndSettle();
    await start(tester);
    expect(find.text('Hesap oluştur'), findsWidgets);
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

  testWidgets('yuvayı kaydet: e-posta, doğrulama, şifre', (tester) async {
    final w = _World()
      ..mode = AppMode.real
      ..created.add('Bizim Ev')
      ..account = (guest: true, needsPassword: false, email: null, pendingEmail: null);
    final c = await pump(tester, w);
    c.read(routerProvider).push('/settings/save-account');
    await tester.pumpAndSettle();
    Future<void> next(String button) async {
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      c.invalidate(accountProvider);
      await tester.pumpAndSettle();
    }

    await tester.enterText(find.byType(TextFormField), 'z@example.com');
    await next('Bağlantı gönder');
    expect(find.textContaining('z@example.com adresine'), findsOneWidget);
    await next('Dokundum, devam et');
    await tester.enterText(find.byType(TextFormField), 'kisa');
    await next('Kaydet');
    expect(w.account!.needsPassword, isTrue);
    await tester.enterText(find.byType(TextFormField), 'uzunparola');
    await next('Kaydet');
    expect(w.account, (guest: false, needsPassword: false, email: 'z@example.com', pendingEmail: null));
  });

  testWidgets('hesapsız çıkışta yuvanın kaybolacağı söylenir', (tester) async {
    final w = _World()
      ..mode = AppMode.real
      ..created.add('Bizim Ev')
      ..account = (guest: true, needsPassword: false, email: null, pendingEmail: null);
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

  for (final route in ['/start', '/join']) {
    testWidgets('$route küçük ekranda, büyük yazıda taşmaz', (tester) async {
      final c = await pump(tester, _World(), size: const Size(320, 568), scale: 2);
      c.read(routerProvider).go(route);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
