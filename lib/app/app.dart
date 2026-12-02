import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/splash/splash_screen.dart';
import '../services/notifications.dart';
import 'providers.dart';
import 'router.dart';
import 'theme.dart';

class EmuYuvaApp extends ConsumerStatefulWidget {
  const EmuYuvaApp({super.key});
  @override
  ConsumerState<EmuYuvaApp> createState() => _EmuYuvaAppState();
}

class _EmuYuvaAppState extends ConsumerState<EmuYuvaApp> {
  bool _ready = false;
  StreamSubscription<String>? _taps;
  String? _pendingRoute;

  @override
  void initState() {
    super.initState();
    _taps = NotificationService.instance.taps.listen(_open);
  }

  void _open(String route) {
    if (!_ready) {
      _pendingRoute = route;
      return;
    }
    // Rota, içerik silinmişse/erişim kalkmışsa kendi "bulunamadı" durumunu gösterir.
    ref.read(routerProvider).push(route);
  }

  Future<void> _warmUp() async {
    await ref.read(activeHouseholdIdProvider.notifier).restore();
    if (ref.read(appModeProvider) == AppMode.real) {
      await ref.read(householdsProvider.future).timeout(const Duration(seconds: 5)).catchError((_) => const <Never>[]);
    }
  }

  @override
  void dispose() {
    _taps?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(themeModeProvider);
    _listenSideEffects();
    if (!_ready) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        home: SplashScreen(
          warmUp: _warmUp,
          onFinished: () {
            setState(() => _ready = true);
            final r = _pendingRoute;
            if (r != null) WidgetsBinding.instance.addPostFrameCallback((_) => _open(r));
          },
        ),
      );
    }
    return MaterialApp.router(
      title: 'EmuYuva',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: mode,
      locale: const Locale('tr'),
      supportedLocales: const [Locale('tr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: ref.watch(routerProvider),
    );
  }

  /// Oturum açılınca cihaz kaydı; iş listesi değişince yerel hatırlatmalar yeniden planlanır.
  void _listenSideEffects() {
    ref.listen(passwordRecoveryProvider, (_, next) {
      if (next.value == true && _ready) ref.read(routerProvider).push('/new-password');
    });
    final hid = ref.watch(activeHouseholdProvider.select((h) => h.value?.id));
    if (hid != null) ref.listen(tasksProvider(hid), (_, _) => _reschedule());
    ref.listen(appModeProvider, (prev, next) {
      if (next == AppMode.real) NotificationService.instance.registerDevice(ref.read(repoProvider));
    });
    ref.listen(activeHouseholdProvider, (_, _) => _reschedule());
  }

  /// Bana atanmış işlerin yerel hatırlatmalarını yeniden planlar (iş listesi veya yuva değişince).
  Future<void> _reschedule() async {
    final h = ref.read(activeHouseholdProvider).value;
    final repo = ref.read(repoProvider);
    if (h == null || repo.isDemo) return;
    try {
      final tasks = await ref.read(tasksProvider(h.id).future);
      final prefs = await repo.notificationPrefs();
      await NotificationService.instance.rescheduleReminders(
        tasks: tasks, me: repo.currentUserId, timezone: h.timezone, enabled: prefs['task_reminders'] != false,
        quietStart: prefs['quiet_start'] as String?, quietEnd: prefs['quiet_end'] as String?,
      );
    } catch (_) {}
  }
}
