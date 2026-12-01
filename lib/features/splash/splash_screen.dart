import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';

/// EMU ailesinin açılış dili (EmuEzan / EmuPrompt ile aynı sıra): önce EMU
/// harfleri belirir, ardından altın yuva yayı soldan sağa çizilir, en son
/// "Yuva" yazısı yükselir. Altında ince altın yükleme çubuğu, uygulama
/// hazırlanırken dolar. Animasyonlar kapalıysa logo sabit gösterilir.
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
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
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
    final size = MediaQuery.sizeOf(context);
    final w = (size.shortestSide * 0.56).clamp(160.0, 280.0);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: ColoredBox(
        color: SplashScreen.background,
        child: Center(
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) => Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(width: w, child: AspectRatio(aspectRatio: logoAspect, child: AnimatedLogo(progress: _c.value))),
              const SizedBox(height: 36),
              _ProgressBar(width: w * 0.6, value: _warmed && _animated ? 1 : Curves.easeOutCubic.transform(_c.value) * 0.92),
            ]),
          ),
        ),
      ),
    );
  }
}

const logoAspect = 807 / 816;

/// Logonun piksellerinden ayrılmış üç katmanı sırayla açar.
class AnimatedLogo extends StatelessWidget {
  const AnimatedLogo({super.key, required this.progress});
  final double progress;

  double _phase(double a, double b, [Curve curve = Curves.easeOutCubic]) => curve.transform(((progress - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final emu = _phase(0.0, 0.32);
    final arc = _phase(0.26, 0.66, Curves.easeInOutCubic);
    final word = _phase(0.6, 0.86);
    return Semantics(
      label: 'EmuYuva',
      image: true,
      child: Stack(fit: StackFit.expand, children: [
        Opacity(opacity: emu, child: Transform.scale(scale: 0.94 + 0.06 * emu, child: Image.asset('assets/brand/logo_emu.png', fit: BoxFit.contain))),
        ClipRect(clipper: _Wipe(arc), child: Image.asset('assets/brand/logo_arc.png', fit: BoxFit.contain)),
        Opacity(opacity: word, child: Transform.translate(offset: Offset(0, 10 * (1 - word)), child: Image.asset('assets/brand/logo_word.png', fit: BoxFit.contain))),
      ]),
    );
  }
}

class _Wipe extends CustomClipper<Rect> {
  _Wipe(this.t);
  final double t;
  @override
  Rect getClip(Size s) => Rect.fromLTWH(0, 0, s.width * t, s.height);
  @override
  bool shouldReclip(_Wipe o) => o.t != t;
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.width, required this.value});
  final double width, value;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Yükleniyor',
        value: '${(value * 100).round()}%',
        child: SizedBox(
          width: width,
          height: 3,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: ColoredBox(
              color: Colors.white.withValues(alpha: 0.12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: AnimatedFractionallySizedBox(
                  duration: const Duration(milliseconds: 200),
                  widthFactor: value.clamp(0.0, 1.0),
                  heightFactor: 1,
                  child: const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Brand.goldDeep, Brand.gold]))),
                ),
              ),
            ),
          ),
        ),
      );
}
