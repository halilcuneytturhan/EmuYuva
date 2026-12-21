import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/auth_screen.dart';
import '../features/auth/new_password_screen.dart';
import '../features/auth/save_account_screen.dart';
import '../features/auth/start_screen.dart';
import '../features/auth/welcome_screen.dart';
import '../features/family/family_screen.dart';
import '../features/guides/guide_detail_screen.dart';
import '../features/guides/guide_editor_screen.dart';
import '../features/guides/guides_screen.dart';
import '../features/guides/voice_capture_screen.dart';
import '../features/home/home_screen.dart';
import '../features/household/create_household_screen.dart';
import '../features/household/join_screen.dart';
import '../features/rehearsal/rehearsal_screen.dart';
import '../features/settings/settings_screens.dart';
import '../features/shell/app_shell.dart';
import '../features/tasks/task_detail_screen.dart';
import '../features/tasks/task_editor_screen.dart';
import '../features/tasks/tasks_screen.dart';
import 'providers.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(appModeProvider, (_, _) => refresh.value++);
  ref.listen(householdsProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/home',
    refreshListenable: refresh,
    redirect: (context, state) {
      final mode = ref.read(appModeProvider);
      final loc = state.matchedLocation;
      const open = ['/welcome', '/auth', '/start', '/legal', '/join'];
      if (mode == AppMode.signedOut) {
        return open.any(loc.startsWith) ? null : '/welcome';
      }
      if (loc.startsWith('/welcome') || loc.startsWith('/auth')) {
        return mode == AppMode.real && state.uri.queryParameters['next'] != null ? state.uri.queryParameters['next'] : '/home';
      }
      if (mode == AppMode.real) {
        final hs = ref.read(householdsProvider);
        final setup = ['/setup', '/start', '/join', '/create', '/settings', '/legal'];
        if (hs.hasValue && hs.value!.isEmpty && !setup.any(loc.startsWith)) return '/setup';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: '/auth', builder: (_, s) => AuthScreen(next: s.uri.queryParameters['next'])),
      GoRoute(path: '/start', builder: (_, _) => const StartScreen()),
      GoRoute(path: '/setup', builder: (_, _) => const SetupChoiceScreen()),
      GoRoute(path: '/create', builder: (_, _) => const CreateHouseholdScreen()),
      GoRoute(path: '/join', builder: (_, s) => JoinScreen(initialCode: s.uri.queryParameters['code'])),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/home', builder: (_, _) => const HomeScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/guides', builder: (_, _) => const GuidesScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/family', builder: (_, _) => const FamilyScreen())]),
        ],
      ),
      GoRoute(
        path: '/guide/new',
        parentNavigatorKey: rootNavigatorKey,
        builder: (_, s) => GuideEditorScreen(template: s.uri.queryParameters['template'], draft: s.extra as Map<String, dynamic>?),
      ),
      GoRoute(path: '/guide/voice', parentNavigatorKey: rootNavigatorKey, builder: (_, _) => const VoiceCaptureScreen()),
      GoRoute(
        path: '/guides/:id',
        parentNavigatorKey: rootNavigatorKey,
        builder: (_, s) => GuideDetailScreen(guideId: s.pathParameters['id']!, trialId: s.uri.queryParameters['trial']),
        routes: [
          GoRoute(path: 'edit', parentNavigatorKey: rootNavigatorKey, builder: (_, s) => GuideEditorScreen(guideId: s.pathParameters['id'])),
          GoRoute(path: 'history', parentNavigatorKey: rootNavigatorKey, builder: (_, s) => GuideHistoryScreen(guideId: s.pathParameters['id']!)),
        ],
      ),
      GoRoute(path: '/tasks', parentNavigatorKey: rootNavigatorKey, builder: (_, _) => const TasksScreen()),
      GoRoute(path: '/task/new', parentNavigatorKey: rootNavigatorKey, builder: (_, s) => TaskEditorScreen(guideId: s.uri.queryParameters['guide'], prefillTitle: s.uri.queryParameters['title'])),
      GoRoute(
        path: '/tasks/:id',
        parentNavigatorKey: rootNavigatorKey,
        builder: (_, s) => TaskDetailScreen(occurrenceId: s.pathParameters['id']!),
        routes: [GoRoute(path: 'edit', parentNavigatorKey: rootNavigatorKey, builder: (_, s) => TaskEditorScreen(occurrenceId: s.pathParameters['id']))],
      ),
      GoRoute(path: '/handovers/:id', parentNavigatorKey: rootNavigatorKey, redirect: (_, _) => '/home'),
      GoRoute(path: '/rehearsal', parentNavigatorKey: rootNavigatorKey, builder: (_, _) => const RehearsalScreen()),
      GoRoute(
        path: '/settings',
        parentNavigatorKey: rootNavigatorKey,
        builder: (_, _) => const SettingsScreen(),
        routes: [
          GoRoute(path: 'notifications', builder: (_, _) => const NotificationSettingsScreen()),
          GoRoute(path: 'subscription', builder: (_, _) => const SubscriptionScreen()),
          GoRoute(path: 'delete-account', builder: (_, _) => const DeleteAccountScreen()),
          GoRoute(path: 'save-account', builder: (_, _) => const SaveAccountScreen()),
          GoRoute(path: 'sync', builder: (_, _) => const SyncStatusScreen()),
          GoRoute(path: 'trash', builder: (_, _) => const TrashScreen()),
        ],
      ),
      GoRoute(path: '/new-password', parentNavigatorKey: rootNavigatorKey, builder: (_, _) => const NewPasswordScreen()),
      GoRoute(path: '/legal/:doc', builder: (_, s) => LegalScreen(doc: s.pathParameters['doc']!)),
    ],
    errorBuilder: (_, _) => const NotFoundScreen(),
  );
});
