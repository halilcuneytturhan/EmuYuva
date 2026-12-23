import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/config.dart';
import '../../app/providers.dart';
import '../../core/errors.dart';
import '../../services/notifications.dart';
import '../../services/purchases.dart';

/// Hesap durumu. [guest]: Apple'a bağlanmamış (anonim) hesap; yalnız bu cihazdan girilir.
typedef AccountInfo = ({bool guest, String? email});

final accountProvider = Provider<AccountInfo?>((ref) {
  if (ref.watch(appModeProvider) != AppMode.real || !AppConfig.hasSupabase) return null;
  final user = ref.watch(authStateProvider).value?.user ?? Supabase.instance.client.auth.currentUser;
  if (user == null) return null;
  return (guest: user.isAnonymous, email: (user.email ?? '').isEmpty ? null : user.email);
});

/// Hesap henüz kaydedilmemiş mi?
final unsavedAccountProvider = Provider<bool>((ref) => ref.watch(accountProvider)?.guest ?? false);

/// Yerel Apple penceresi yalnız iOS'ta var.
final appleSupportedProvider = Provider<bool>((ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS);

/// Projede anonim giriş kapalı; Apple ile girişe yönlendirilmeli.
class GuestDisabled implements Exception {
  const GuestDisabled();
}

/// Bu Apple hesabı daha önce başka bir EmuYuva hesabına bağlanmış.
class AppleAlreadyUsed implements Exception {
  const AppleAlreadyUsed();
}

/// Apple'ın kimlik jetonu ve tekrar oynatmaya karşı ham nonce.
typedef AppleToken = ({String idToken, String nonce});

/// Hesapsız başlama, yuvayı Apple hesabına bağlama ve Apple ile giriş.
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

  /// Apple penceresini açar; kullanıcı vazgeçerse null. Apple'a nonce'un özeti,
  /// Supabase'e ham hali gider. Ad istenmez, uygulamada zaten yazılıyor.
  Future<AppleToken?> appleToken() async {
    final random = Random.secure();
    final nonce = base64Url.encode(List.generate(32, (_) => random.nextInt(256)));
    try {
      final c = await SignInWithApple.getAppleIDCredential(
        scopes: const [AppleIDAuthorizationScopes.email],
        nonce: sha256.convert(utf8.encode(nonce)).toString(),
      );
      final idToken = c.identityToken;
      if (idToken == null) throw const AppError('apple_failed');
      return (idToken: idToken, nonce: nonce);
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return null;
      throw const AppError('apple_failed');
    } on SignInWithAppleException {
      throw const AppError('apple_failed');
    }
  }

  /// Açık hesapsız yuvayı Apple hesabına bağlar; kullanıcı kimliği ve veriler değişmez.
  Future<void> linkApple(AppleToken t) async {
    try {
      await _auth.linkIdentityWithIdToken(provider: OAuthProvider.apple, idToken: t.idToken, nonce: t.nonce);
    } on AuthException catch (e) {
      if (e.code == 'identity_already_exists' || e.code == 'email_exists') throw const AppleAlreadyUsed();
      throw AppError.from(e);
    }
  }

  /// Apple hesabına bağlı yuvaya girer. Adı olmayan yeni hesapsa true döner.
  Future<bool> signInWithApple(AppleToken t) async {
    final res = await _auth.signInWithIdToken(provider: OAuthProvider.apple, idToken: t.idToken, nonce: t.nonce);
    return '${res.user?.userMetadata?['display_name'] ?? ''}'.isEmpty;
  }

  Future<void> setName(String name) => _auth.updateUser(UserAttributes(data: {'display_name': name}));
}

final accountServiceProvider = Provider<AccountService>((ref) => const AccountService());

/// Hesap değişirken önceki hesabın bu cihazdaki izlerini siler.
final clearDeviceDataProvider = Provider<Future<void> Function()>((ref) => () async {
      await NotificationService.instance.clearAll();
      await ref.read(localStoreProvider).purgeAll();
      await ref.read(activeHouseholdIdProvider.notifier).select(null);
      await ref.read(purchaseServiceProvider).logOut().catchError((_) {});
      await secureStorage.delete(key: aiConsentKey);
    });

/// Oturum yoksa hesapsız oturum açar (yarım kalan işlem tekrar denenebilir).
/// Apple ile yeni açılmış hesapta yalnız adı kaydeder.
Future<void> ensureSession(WidgetRef ref, String name) async {
  final service = ref.read(accountServiceProvider);
  if (ref.read(appModeProvider) != AppMode.signedOut) {
    if (name.isEmpty || ref.read(unsavedAccountProvider)) return;
    await service.setName(name);
    await ref.read(repoProvider).updateProfile(displayName: name);
    return;
  }
  await service.signInAsGuest(name);
  // Oturum olayı akıştan gelmeden depo yeni kullanıcıya geçsin.
  ref.invalidate(appModeProvider);
}
