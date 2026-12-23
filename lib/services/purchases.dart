import 'dart:io';

import 'package:flutter/services.dart' show PlatformException;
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

  /// true: abonelik açıldı; false: kullanıcı mağaza penceresinde vazgeçti.
  Future<bool> buy(String userId, Package p) async {
    await ensure(userId);
    final PurchaseResult result;
    try {
      result = await Purchases.purchase(PurchaseParams.package(p));
    } on PlatformException catch (e) {
      if (PurchasesErrorHelper.getErrorCode(e) == PurchasesErrorCode.purchaseCancelledError) return false;
      throw _storeError(e);
    }
    if (!result.customerInfo.entitlements.active.containsKey(AppConfig.revenueCatEntitlement)) {
      throw const AppError('purchase_unverified');
    }
    return true;
  }

  /// Mağaza hatası; kod (RC2 gibi) destek için mesajın sonunda görünür.
  static AppError _storeError(PlatformException e) {
    final code = PurchasesErrorHelper.getErrorCode(e);
    return AppError(switch (code) {
      PurchasesErrorCode.paymentPendingError => 'purchase_pending',
      PurchasesErrorCode.productAlreadyPurchasedError ||
      PurchasesErrorCode.receiptAlreadyInUseError ||
      PurchasesErrorCode.receiptInUseByOtherSubscriberError => 'purchase_already_owned',
      PurchasesErrorCode.purchaseNotAllowedError => 'purchase_not_allowed',
      PurchasesErrorCode.networkError || PurchasesErrorCode.offlineConnectionError => 'purchase_network',
      _ => 'purchase_failed',
    }, 'RC${code.index}');
  }

  Future<bool> restore(String userId) async {
    await ensure(userId);
    final CustomerInfo info;
    try {
      info = await Purchases.restorePurchases();
    } on PlatformException catch (e) {
      if (PurchasesErrorHelper.getErrorCode(e) == PurchasesErrorCode.purchaseCancelledError) return false;
      throw _storeError(e);
    }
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
