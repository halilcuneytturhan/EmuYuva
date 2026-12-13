import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';

/// Sade açılış: bordo zemin üzerinde logo yumuşakça belirir; uygulama
/// hazırlanınca geçilir. Animasyonlar kapalıysa logo sabit gösterilir.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.warmUp, required this.onFinished});

  final Future<void> Function() warmUp;
  final VoidCallback onFinished;

  /// Yerel açılış ekranıyla aynı zemin; geçişte renk sıçraması olmaz.
  static const background = Brand.burgundy;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  bool _warmed = false, _animated = false, _done = false;
  Timer? _safety;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        _animated = true;
        _maybeFinish();
      }
    });
    _safety = Timer(const Duration(seconds: 6), () {
      _warmed = _animated = true;
      _maybeFinish();
    });
    unawaited(_warm());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
      _animated = true;
      _maybeFinish();
    } else if (!_c.isAnimating && _c.value == 0) {
      _c.forward();
    }
  }

  Future<void> _warm() async {
    try {
      await widget.warmUp();
    } catch (_) {
      // Hazırlık hatası açılışı durdurmaz; ekranlar kendi hata durumlarını gösterir.
    }
    _warmed = true;
    _maybeFinish();
  }

  void _maybeFinish() {
    if (_done || !_warmed || !_animated || !mounted) return;
    _done = true;
    _safety?.cancel();
    widget.onFinished();
  }

  @override
  void dispose() {
    _safety?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = (MediaQuery.sizeOf(context).shortestSide * 0.46).clamp(140.0, 240.0);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: ColoredBox(
        color: SplashScreen.background,
        child: Center(
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, child) {
              final t = Curves.easeOutCubic.transform(_c.value);
              return Opacity(opacity: t, child: Transform.scale(scale: 0.92 + 0.08 * t, child: child));
            },
            child: SizedBox(width: w, child: const BrandLogo()),
          ),
        ),
      ),
    );
  }
}

const logoAspect = 806 / 818;

/// Tek parça, şeffaf zeminli EmuYuva logosu.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'EmuYuva',
        image: true,
        child: AspectRatio(aspectRatio: logoAspect, child: Image.asset('assets/brand/logo.png', fit: BoxFit.contain)),
      );
}
