import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/demo_repository.dart';
import '../data/local_store.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../data/supabase_repository.dart';
import 'config.dart';
import 'theme.dart';

enum AppMode { signedOut, demo, real }

const secureStorage = FlutterSecureStorage();

/// Yapay zekâ izni hesaba aittir: çıkışta ve hesap silinince kaldırılır,
/// aynı telefona giren başka hesaba yeniden sorulur.
const aiConsentKey = 'ai_consent_google_v1';

final localStoreProvider = Provider<LocalStore>((ref) => throw UnimplementedError('main içinde override edilir'));

/// Supabase oturum değişimlerini dinler.
final authStateProvider = StreamProvider<Session?>((ref) {
  if (!AppConfig.hasSupabase) return Stream.value(null);
  final auth = Supabase.instance.client.auth;
  return auth.onAuthStateChange.map((e) => e.session);
});

class DemoModeNotifier extends Notifier<bool> {
  @override
  bool build() => false;
  void set(bool v) => state = v;
}

final demoModeProvider = NotifierProvider<DemoModeNotifier, bool>(DemoModeNotifier.new);

final appModeProvider = Provider<AppMode>((ref) {
  if (ref.watch(demoModeProvider)) return AppMode.demo;
  final session = ref.watch(authStateProvider).value ?? (AppConfig.hasSupabase ? Supabase.instance.client.auth.currentSession : null);
  return session == null ? AppMode.signedOut : AppMode.real;
});

final _demoRepo = Provider<DemoRepository>((ref) => DemoRepository());

final repoProvider = Provider<YuvaRepository>((ref) {
  final mode = ref.watch(appModeProvider);
  if (mode == AppMode.demo) return ref.watch(_demoRepo);
  if (!AppConfig.hasSupabase) return ref.watch(_demoRepo);
  // Kullanıcı değişince yeni depo örneği oluşur.
  ref.watch(authStateProvider.select((s) => s.value?.user.id));
  return SupabaseRepository(Supabase.instance.client, ref.watch(localStoreProvider));
});

// --------------------------------------------------------------------- yuva
class ActiveHouseholdNotifier extends Notifier<String?> {
  static const _key = 'active_household';
  @override
  String? build() {
    ref.watch(appModeProvider);
    return null;
  }

  Future<void> restore() async {
    try {
      state = await secureStorage.read(key: _key);
    } catch (_) {}
  }

  Future<void> select(String? id) async {
    state = id;
    final repo = ref.read(repoProvider);
    if (repo.isDemo) return;
    try {
      if (id == null) {
        await secureStorage.delete(key: _key);
      } else {
        await secureStorage.write(key: _key, value: id);
        await repo.updateProfile(activeHouseholdId: id);
      }
    } catch (_) {}
  }
}

final activeHouseholdIdProvider = NotifierProvider<ActiveHouseholdNotifier, String?>(ActiveHouseholdNotifier.new);

final householdsProvider = FutureProvider<List<Household>>((ref) => ref.watch(repoProvider).myHouseholds());

/// Seçili yuva; seçim geçersizse ilk yuvaya düşer.
final activeHouseholdProvider = FutureProvider<Household?>((ref) async {
  final list = await ref.watch(householdsProvider.future);
  if (list.isEmpty) return null;
  final id = ref.watch(activeHouseholdIdProvider);
  return list.firstWhere((h) => h.id == id, orElse: () => list.first);
});

// --------------------------------------------------------------------- veriler
final membersProvider = FutureProvider.family<List<Member>, String>((ref, h) => ref.watch(repoProvider).members(h));
final doneInMonthProvider = FutureProvider.autoDispose.family<List<DoneTask>, (String, DateTime)>((ref, k) => ref.watch(repoProvider).doneInMonth(k.$1, k.$2));
final guidesProvider = FutureProvider.family<List<Guide>, String>((ref, h) => ref.watch(repoProvider).guides(h));
final archivedGuidesProvider = FutureProvider.family<List<Guide>, String>((ref, h) async =>
    (await ref.watch(repoProvider).guides(h, includeArchived: true)).where((g) => g.archived).toList());
final trashGuidesProvider = FutureProvider.family<List<Guide>, String>((ref, h) => ref.watch(repoProvider).guides(h, trash: true));
final guideProvider = FutureProvider.family<Guide, String>((ref, id) => ref.watch(repoProvider).guide(id));
final feedbackProvider = FutureProvider.family<List<Feedback>, String>((ref, id) => ref.watch(repoProvider).feedback(id));
final tasksProvider = FutureProvider.family<List<TaskItem>, String>((ref, h) => ref.watch(repoProvider).tasks(h, from: DateTime.now().subtract(const Duration(days: 60))));
final handoversProvider = FutureProvider.family<List<Handover>, String>((ref, h) => ref.watch(repoProvider).handovers(h));
final activityProvider = FutureProvider.family<List<Activity>, String>((ref, h) => ref.watch(repoProvider).activity(h));
final trialsProvider = FutureProvider.family<List<TrialRequest>, String>((ref, h) => ref.watch(repoProvider).myTrials(h));
final openFeedbackProvider = FutureProvider.family<int, String>((ref, h) => ref.watch(repoProvider).openFeedbackCount(h));
final planProvider = FutureProvider.family<PlanInfo, String>((ref, h) => ref.watch(repoProvider).planInfo(h));

/// Kişinin kendi iş sırası ("Bugün" ve "Bana ait"). Yalnız bu telefonda durur.
class MyTaskOrder extends AsyncNotifier<List<String>> {
  MyTaskOrder(this.householdId);
  final String householdId;
  String get _key => 'my_order:$householdId';

  @override
  Future<List<String>> build() async {
    final repo = ref.watch(repoProvider);
    final uid = repo.currentUserId;
    if (repo.isDemo || uid == null) return const [];
    return List<String>.from(await ref.watch(localStoreProvider).get<List<dynamic>>(uid, _key) ?? const []);
  }

  Future<void> save(List<String> seriesIds) async {
    state = AsyncData(seriesIds);
    final repo = ref.read(repoProvider);
    final uid = repo.currentUserId;
    if (repo.isDemo || uid == null) return;
    await ref.read(localStoreProvider).put(uid, householdId, _key, seriesIds);
  }
}

final myTaskOrderProvider = AsyncNotifierProvider.family<MyTaskOrder, List<String>, String>(MyTaskOrder.new);

/// Aile planı daveti: mağaza açıkken ve yuva ücretsiz plandayken görünür.
final planPromoProvider = Provider<bool>((ref) =>
    AppConfig.hasPurchases && ref.watch(appModeProvider) == AppMode.real && ref.watch(activeHouseholdProvider).value?.plan == 'free');

/// Aile planı özellikleri açık mı? Örnek yuvada tanıtım için açıktır.
bool familyFeatures(Household? h, AppMode mode) => h != null && (h.isFamily || mode == AppMode.demo);

/// Uygulamanın o anki rengi: açık yuvanın seçtiği renk, plan yoksa varsayılan.
final houseColorProvider = Provider<HouseColor>((ref) {
  final mode = ref.watch(appModeProvider);
  if (mode == AppMode.signedOut) return HouseColor.bordo;
  final h = ref.watch(activeHouseholdProvider).value;
  return familyFeatures(h, mode) ? HouseColor.parse(h!.color) : HouseColor.bordo;
});

/// Bir yuvadaki her şeyi yeniler.
void refreshHousehold(WidgetRef ref, String h) {
  ref.invalidate(guidesProvider(h));
  ref.invalidate(tasksProvider(h));
  ref.invalidate(handoversProvider(h));
  ref.invalidate(activityProvider(h));
  ref.invalidate(doneInMonthProvider);
  ref.invalidate(trialsProvider(h));
  ref.invalidate(openFeedbackProvider(h));
  ref.invalidate(membersProvider(h));
  ref.invalidate(planProvider(h));
  ref.invalidate(archivedGuidesProvider(h));
  ref.invalidate(trashGuidesProvider(h));
}

// --------------------------------------------------------------------- bağlantı / senkron
final connectivityProvider = StreamProvider<bool>((ref) async* {
  final c = Connectivity();
  bool online(List<ConnectivityResult> r) => r.any((x) => x != ConnectivityResult.none);
  yield online(await c.checkConnectivity());
  yield* c.onConnectivityChanged.map(online);
});

final pendingOpsProvider = StreamProvider<List<PendingOp>>((ref) {
  final repo = ref.watch(repoProvider);
  final uid = repo.currentUserId;
  if (repo.isDemo || uid == null) return Stream.value(const []);
  return ref.watch(localStoreProvider).watchPending(uid);
});

/// Bağlantı geri gelince bekleyen işlemleri gönderir.
final syncControllerProvider = Provider<void>((ref) {
  ref.listen(connectivityProvider, (prev, next) async {
    if (next.value == true && prev?.value != true) {
      final repo = ref.read(repoProvider);
      if (repo is SupabaseRepository) {
        final sent = await repo.flushPending();
        if (sent > 0) {
          final h = ref.read(activeHouseholdIdProvider);
          if (h != null) {
            ref.invalidate(tasksProvider(h));
            ref.invalidate(guidesProvider(h));
          }
        }
      }
    }
  });
});

// --------------------------------------------------------------------- tema
class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const _key = 'theme_mode';
  @override
  ThemeMode build() {
    _load();
    return ThemeMode.system;
  }

  Future<void> _load() async {
    try {
      final v = await secureStorage.read(key: _key);
      if (v != null) state = ThemeMode.values.byName(v);
    } catch (_) {}
  }

  Future<void> set(ThemeMode m) async {
    state = m;
    try {
      await secureStorage.write(key: _key, value: m.name);
    } catch (_) {}
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);
