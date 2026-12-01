import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'app/config.dart';
import 'app/providers.dart';
import 'data/local_store.dart';
import 'services/notifications.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('tr');
  if (AppConfig.hasSupabase) {
    // Oturum belirteçleri platformun güvenli deposunda (Keychain / Keystore) tutulur.
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabaseAnonKey,
      authOptions: const FlutterAuthClientOptions(authFlowType: AuthFlowType.pkce, localStorage: SecureSessionStorage()),
    );
  }
  await NotificationService.instance.init();
  runApp(ProviderScope(
    overrides: [localStoreProvider.overrideWithValue(LocalStore())],
    child: const EmuYuvaApp(),
  ));
}

/// Supabase oturumunu SharedPreferences yerine güvenli depoda saklar.
class SecureSessionStorage extends LocalStorage {
  const SecureSessionStorage();
  static const _key = 'sb_session';

  @override
  Future<void> initialize() async {}
  @override
  Future<bool> hasAccessToken() async => (await secureStorage.read(key: _key)) != null;
  @override
  Future<String?> accessToken() => secureStorage.read(key: _key);
  @override
  Future<void> persistSession(String persistSessionString) => secureStorage.write(key: _key, value: persistSessionString);
  @override
  Future<void> removePersistedSession() => secureStorage.delete(key: _key);
}
