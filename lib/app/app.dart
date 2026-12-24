import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/keyboard.dart';
import '../features/splash/splash_screen.dart';
import '../data/task_order.dart';
import '../services/home_widget.dart';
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
    final house = ref.watch(houseColorProvider);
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
      theme: buildTheme(Brightness.light, house),
      darkTheme: buildTheme(Brightness.dark, house),
      themeMode: mode,
      locale: const Locale('tr'),
      supportedLocales: const [Locale('tr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: ref.watch(routerProvider),
      builder: (_, child) => KeyboardDismisser(child: child!),
    );
  }

  /// Oturum açılınca cihaz kaydı; iş listesi değişince yerel hatırlatmalar yeniden planlanır.
  void _listenSideEffects() {
    final hid = ref.watch(activeHouseholdProvider.select((h) => h.value?.id));
    if (hid != null) {
      ref.listen(tasksProvider(hid), (_, _) => _reschedule());
      ref.listen(myTaskOrderProvider(hid), (_, _) => _updateWidget());
    }
    ref.listen(appModeProvider, (prev, next) {
      if (next == AppMode.real) NotificationService.instance.registerDevice(ref.read(repoProvider));
      if (next == AppMode.signedOut) HomeWidgetService.clear();
    });
    ref.listen(activeHouseholdProvider, (_, _) => _reschedule());
  }

  Future<void> _updateWidget() async {
    final h = ref.read(activeHouseholdProvider).value;
    final repo = ref.read(repoProvider);
    if (h == null || repo.isDemo) return;
    try {
      final tasks = sortTasks(await ref.read(tasksProvider(h.id).future), mine: await ref.read(myTaskOrderProvider(h.id).future));
      // Beklerken çıkış yapıldıysa eski işler geri yazılmasın.
      if (!mounted || ref.read(appModeProvider) != AppMode.real || ref.read(activeHouseholdProvider).value?.id != h.id) return;
      await HomeWidgetService.update(widgetPayload(household: h, tasks: tasks, me: repo.currentUserId, today: DateTime.now()));
    } catch (_) {}
  }

  /// Bana atanmış işlerin yerel hatırlatmalarını yeniden planlar (iş listesi veya yuva değişince).
  Future<void> _reschedule() async {
    unawaited(_updateWidget());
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
