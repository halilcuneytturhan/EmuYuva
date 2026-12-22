import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/config.dart';
import '../../app/providers.dart';

/// Yüklenmiş, gösterilmeye hazır banner.
typedef LoadedBanner = ({Size size, Widget view, VoidCallback dispose});

/// Reklam platformu; testlerde sahtesiyle değiştirilir.
abstract class AdsGateway {
  Future<LoadedBanner?> loadBanner();
  Future<bool> privacyOptionsRequired();
  Future<void> showPrivacyOptions();
}

/// AdMob. Reklamlar her zaman kişiselleştirilmeden istenir; bu yüzden takip izni
/// (ATT) sorulmaz. Yuva içeriği reklam isteğine hiç eklenmez.
class AdMobGateway implements AdsGateway {
  AdMobGateway(this._unitId);
  final String _unitId;
  Future<bool>? _ready;

  Future<bool> _prepare() async {
    try {
      final consent = Completer<void>();
      void done([FormError? _]) => consent.isCompleted ? null : consent.complete();
      // AB ve İngiltere'de Google'ın izin formu; Türkiye'de form çıkmaz.
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () => ConsentForm.loadAndShowConsentFormIfRequired(done),
        done,
      );
      await consent.future;
      if (!await ConsentInformation.instance.canRequestAds()) {
        _ready = null;
        return false;
      }
      await MobileAds.instance.updateRequestConfiguration(RequestConfiguration(maxAdContentRating: MaxAdContentRating.g));
      await MobileAds.instance.initialize();
      return true;
    } catch (e) {
      debugPrint('Reklam başlatılamadı: $e');
      _ready = null;
      return false;
    }
  }

  @override
  Future<LoadedBanner?> loadBanner() async {
    if (!await (_ready ??= _prepare())) return null;
    final result = Completer<LoadedBanner?>();
    final banner = BannerAd(
      size: AdSize.largeBanner,
      adUnitId: _unitId,
      request: const AdRequest(nonPersonalizedAds: true),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (result.isCompleted) return; // kendiliğinden yenilendi
          final b = ad as BannerAd;
          result.complete((size: Size(b.size.width.toDouble(), b.size.height.toDouble()), view: AdWidget(ad: b), dispose: () => unawaited(b.dispose())));
        },
        onAdFailedToLoad: (ad, error) {
          if (result.isCompleted) return; // yenileme başarısız; eldeki reklam kalır
          debugPrint('Reklam yüklenemedi: ${error.message}');
          ad.dispose();
          result.complete(null);
        },
      ),
    );
    await banner.load();
    return result.future;
  }

  @override
  Future<bool> privacyOptionsRequired() async {
    try {
      return await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() == PrivacyOptionsRequirementStatus.required;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> showPrivacyOptions() => ConsentForm.showPrivacyOptionsForm((_) {});
}

/// Reklam birimi tanımlı değilse null: hiçbir yerde reklam görünmez.
final adsGatewayProvider = Provider<AdsGateway?>((ref) {
  if (kIsWeb) return null;
  final unit = switch (defaultTargetPlatform) {
    TargetPlatform.iOS => AppConfig.admobBannerIos,
    TargetPlatform.android => AppConfig.admobBannerAndroid,
    _ => '',
  };
  return unit.isEmpty ? null : AdMobGateway(unit);
});

/// Örnek yuvada ve aile planında reklam yok.
final adsVisibleProvider = Provider<bool>((ref) =>
    ref.watch(adsGatewayProvider) != null &&
    ref.watch(appModeProvider) == AppMode.real &&
    ref.watch(activeHouseholdProvider).value?.plan == 'free');

final adPrivacyOptionsProvider = FutureProvider.autoDispose<bool>((ref) async => await ref.watch(adsGatewayProvider)?.privacyOptionsRequired() ?? false);

/// Listenin en altındaki reklam. Yüklenene kadar yer kaplamaz; en altta olduğu
/// için geldiğinde içeriği kaydırmaz.
class AdBanner extends ConsumerWidget {
  const AdBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref.watch(adsVisibleProvider) ? const _Banner() : const SizedBox.shrink();
}

class _Banner extends ConsumerStatefulWidget {
  const _Banner();
  @override
  ConsumerState<_Banner> createState() => _BannerState();
}

class _BannerState extends ConsumerState<_Banner> {
  LoadedBanner? _ad;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final ad = await ref.read(adsGatewayProvider)?.loadBanner();
    if (!mounted) return ad?.dispose();
    setState(() => _ad = ad);
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (ad == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(children: [
        Text('Reklam', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 6),
        SizedBox.fromSize(size: ad.size, child: ad.view),
        // Reklamdan ayrı dursun ki yanlışlıkla reklama dokunulmasın.
        if (AppConfig.hasPurchases) ...[
          const SizedBox(height: 12),
          TextButton(onPressed: () => context.push('/settings/subscription'), child: const Text('Reklamsız kullan')),
        ],
      ]),
    );
  }
}
