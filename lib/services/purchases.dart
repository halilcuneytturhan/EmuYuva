import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../app/config.dart';
import '../core/errors.dart';

/// RevenueCat sarmalayıcısı. Anahtar yoksa satın alma devre dışıdır ve
/// arayüz bunu açıkça söyler; sahte başarı gösterilmez.
/// Haklar backend'de RevenueCat webhook'u ile doğrulanır; istemcideki
/// durum yalnızca gösterim içindir.
class PurchaseService {
  bool _configured = false;
  String? _userId;

  static String get _apiKey => Platform.isIOS ? AppConfig.revenueCatAppleKey : AppConfig.revenueCatGoogleKey;
  bool get available => _apiKey.isNotEmpty;

  Future<void> ensure(String userId) async {
    if (!available) throw const AppError('purchases_not_configured');
    if (!_configured) {
      // app_user_id = Supabase kullanıcı kimliği; webhook bununla eşleşir.
      await Purchases.configure(PurchasesConfiguration(_apiKey)..appUserID = userId);
      _configured = true;
      _userId = userId;
    } else if (_userId != userId) {
      await Purchases.logIn(userId);
      _userId = userId;
    }
  }

  /// Mağazadan gerçek paketler ve fiyatlar.
  Future<List<Package>> packages(String userId) async {
    await ensure(userId);
    final offerings = await Purchases.getOfferings();
    return offerings.current?.availablePackages.where((p) => p.packageType == PackageType.monthly || p.packageType == PackageType.annual).toList() ?? const [];
  }

  Future<bool> buy(String userId, Package p) async {
    await ensure(userId);
    try {
      final result = await Purchases.purchase(PurchaseParams.package(p));
      return result.customerInfo.entitlements.active.containsKey(AppConfig.revenueCatEntitlement);
    } on PurchasesError catch (e) {
      if (e.code == PurchasesErrorCode.purchaseCancelledError) return false;
      rethrow;
    }
  }

  Future<bool> restore(String userId) async {
    await ensure(userId);
    final info = await Purchases.restorePurchases();
    return info.entitlements.active.containsKey(AppConfig.revenueCatEntitlement);
  }

  Future<CustomerInfo> refresh(String userId) async {
    await ensure(userId);
    await Purchases.invalidateCustomerInfoCache();
    return Purchases.getCustomerInfo();
  }

  Future<String?> managementUrl(String userId) async => (await refresh(userId)).managementURL;

  Future<void> logOut() async {
    if (_configured && !(await Purchases.isAnonymous)) await Purchases.logOut();
    _userId = null;
  }
}

final purchaseService = PurchaseService();

final purchaseServiceProvider = Provider<PurchaseService>((ref) => purchaseService);
