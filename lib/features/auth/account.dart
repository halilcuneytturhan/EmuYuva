import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/config.dart';
import '../../app/providers.dart';
import '../../core/errors.dart';

/// Hesap durumu. [guest]: e-postasız (anonim) hesap; yalnız bu cihazdan girilir.
/// [needsPassword]: e-posta doğrulandı, şifre henüz belirlenmedi.
typedef AccountInfo = ({bool guest, bool needsPassword, String? email, String? pendingEmail});

final accountProvider = Provider<AccountInfo?>((ref) {
  if (ref.watch(appModeProvider) != AppMode.real || !AppConfig.hasSupabase) return null;
  final user = ref.watch(authStateProvider).value?.user ?? Supabase.instance.client.auth.currentUser;
  if (user == null) return null;
  String? filled(String? v) => (v ?? '').isEmpty ? null : v;
  return (
    guest: user.isAnonymous,
    needsPassword: !user.isAnonymous && user.userMetadata?['needs_password'] == true,
    email: filled(user.email),
    pendingEmail: filled(user.newEmail),
  );
});

/// Hesap henüz tam kaydedilmemiş mi (e-posta ya da şifre eksik)?
final unsavedAccountProvider = Provider<bool>((ref) {
  final a = ref.watch(accountProvider);
  return a != null && (a.guest || a.needsPassword);
});

/// Projede anonim giriş kapalı; e-postayla kayda yönlendirilmeli.
class GuestDisabled implements Exception {
  const GuestDisabled();
}

/// Hesapsız başlama ve sonradan e-posta + şifre ekleme.
class AccountService {
  const AccountService();

  GoTrueClient get _auth => Supabase.instance.client.auth;

  Future<void> signInAsGuest(String name) async {
    try {
      await _auth.signInAnonymously(data: {'display_name': name});
    } on AuthException catch (e) {
      if (e.code == 'anonymous_provider_disabled' || e.message.contains('Anonymous sign-ins are disabled')) throw const GuestDisabled();
      throw AppError.from(e);
    }
  }

  /// Doğrulama bağlantısı gönderir. Şifre ancak adres doğrulanınca eklenebilir.
  Future<void> addEmail(String email) =>
      _auth.updateUser(UserAttributes(email: email, data: {'needs_password': true}), emailRedirectTo: AppConfig.authRedirect);

  Future<void> setPassword(String password) => _auth.updateUser(UserAttributes(password: password, data: {'needs_password': false}));

  /// Bağlantı başka cihazda açıldıysa güncel durumu sunucudan alır.
  Future<void> refresh() => _auth.refreshSession();
}

final accountServiceProvider = Provider<AccountService>((ref) => const AccountService());

/// Oturum yoksa hesapsız oturum açar; varsa dokunmaz (yarım kalan işlem tekrar denenebilir).
Future<void> ensureSession(WidgetRef ref, String name) async {
  if (ref.read(appModeProvider) != AppMode.signedOut) return;
  await ref.read(accountServiceProvider).signInAsGuest(name);
  // Oturum olayı akıştan gelmeden depo yeni kullanıcıya geçsin.
  ref.invalidate(appModeProvider);
}
