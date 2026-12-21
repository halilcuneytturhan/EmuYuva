import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';

/// EMU ailesinin açılış dili (EmuAstro ile aynı tasarım ve zamanlama): önce
/// EMU harfleri, ardından altın yuva yayı soldan sağa çizilir, en son "YUVA"
/// belirir; altta ince yükleme çubuğu dolar. Arkada parıldayan ışıklar ve
/// zodyak yerine ev simgelerinden oluşan yavaşça dönen bir çark durur.
/// Animasyonlar kapalıysa logo sabit gösterilir.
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
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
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
    // Logo katmanlarını önceden yükle; ilk karede boşluk olmasın.
    for (final a in ['emu', 'arc']) {
      precacheImage(AssetImage('assets/brand/layer_$a.png'), context);
    }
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
    if (!mounted) return;
    setState(() => _warmed = true);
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
    final w = (MediaQuery.sizeOf(context).shortestSide * 0.52).clamp(150.0, 260.0);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: ColoredBox(
        color: SplashScreen.background,
        child: Stack(fit: StackFit.expand, children: [
          HomeWheel(progress: _c, logoWidth: w),
          Center(
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) => Column(mainAxisSize: MainAxisSize.min, children: [
                BrandLogo(width: w, progress: _c.value),
                const SizedBox(height: 36),
                // Hazırlık sürüyorsa çubuk sona varmaz; bitince dolar.
                _ProgressBar(width: w * 0.62, value: Curves.easeOutCubic.transform(_c.value) * (_warmed ? 1 : 0.92)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.width, required this.value});
  final double width, value;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        height: 3,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: ColoredBox(
            color: Colors.white.withValues(alpha: 0.12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: value.clamp(0.0, 1.0),
                heightFactor: 1,
                child: const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Brand.gold, Brand.cream]))),
              ),
            ),
          ),
        ),
      );
}

/// EmuYuva logosu: EMU harfleri, altın yay ve altında "YUVA" yazısı.
/// [progress] 0..1 arası açılış sırasını yürütür; 1 iken sabit logodur.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, required this.width, this.progress = 1});
  final double width, progress;

  double _phase(double a, double b, [Curve curve = Curves.easeOutCubic]) => curve.transform(((progress - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final emu = _phase(0, 0.32);
    final arc = _phase(0.26, 0.66, Curves.easeInOutCubic);
    final word = _phase(0.6, 0.84);
    return Semantics(
      label: 'EmuYuva',
      image: true,
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        height: width * 897 / 900,
        child: Stack(fit: StackFit.expand, children: [
          Opacity(opacity: emu, child: Transform.scale(scale: 0.94 + 0.06 * emu, child: Image.asset('assets/brand/layer_emu.png'))),
          ClipRect(clipper: _Wipe(arc), child: Image.asset('assets/brand/layer_arc.png')),
          Opacity(opacity: word, child: Transform.translate(offset: Offset(0, 10 * (1 - word)), child: _YuvaWord(w: width, t: word))),
        ]),
      ),
    );
  }
}

/// Logonun altındaki "YUVA": geniş aralıklı harfler, iki yanda ince altın
/// çizgiler. Belirirken harf aralığı hafifçe açılır.
class _YuvaWord extends StatelessWidget {
  const _YuvaWord({required this.w, required this.t});
  final double w, t;

  @override
  Widget build(BuildContext context) {
    Widget rule(bool left) => Container(
          width: w * 0.13 * t,
          height: 1,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: left ? [Brand.gold.withValues(alpha: 0), Brand.gold] : [Brand.gold, Brand.gold.withValues(alpha: 0)]),
          ),
        );
    return Align(
      alignment: const Alignment(0, 0.9),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          rule(true),
          SizedBox(width: w * 0.045),
          // Harfler ayrı dizilir: aralık her platformda aynı, yazı tam ortada.
          for (var i = 0; i < 4; i++) ...[
            if (i > 0) SizedBox(width: w * (0.05 + 0.025 * t)),
            Text(
              'YUVA'[i],
              textScaler: TextScaler.noScaling,
              style: TextStyle(fontFamily: 'Figtree', fontWeight: FontWeight.w600, fontSize: w * 0.1, height: 1, color: Brand.cream, decoration: TextDecoration.none),
            ),
          ],
          SizedBox(width: w * 0.045),
          rule(false),
        ]),
      ),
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

/// Açılış arka planı: yanıp sönen ışıklar ve logonun arkasında soluk, ince
/// altın çizgili ev çarkı (EmuAstro'daki zodyak çarkının karşılığı).
class HomeWheel extends StatelessWidget {
  const HomeWheel({super.key, required this.logoWidth, this.progress = kAlwaysCompleteAnimation, this.centerShift = 20});
  final Animation<double> progress;
  final double logoWidth;

  /// Çark merkezinin alanın ortasından ne kadar yukarıda duracağı.
  final double centerShift;

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _WheelPainter(progress, logoWidth, centerShift)));
}

class _WheelPainter extends CustomPainter {
  _WheelPainter(this.t, this.logo, this.shift) : super(repaint: t);
  final Animation<double> t;
  final double logo, shift;

  static const _icons = [
    Icons.cottage_rounded,
    Icons.key_rounded,
    Icons.soup_kitchen_rounded,
    Icons.pets_rounded,
    Icons.shopping_basket_rounded,
    Icons.local_laundry_service_rounded,
    Icons.local_florist_rounded,
    Icons.medication_rounded,
    Icons.lightbulb_rounded,
    Icons.child_care_rounded,
    Icons.build_rounded,
    Icons.favorite_rounded,
  ];

  // Sabit tohumlu ışık alanı: her açılışta aynı düzen.
  static final List<({double x, double y, double r, double phase, bool gold})> _lights = () {
    final r = math.Random(7);
    return List.generate(
      46,
      (_) => (x: r.nextDouble(), y: r.nextDouble(), r: 0.6 + r.nextDouble() * 1.4, phase: r.nextDouble(), gold: r.nextDouble() < 0.18),
    );
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    final c = Offset(size.width / 2, size.height / 2 - shift);

    final lightsIn = Curves.easeOut.transform((v / 0.35).clamp(0.0, 1.0));
    final paint = Paint();
    for (final s in _lights) {
      final tw = 0.35 + 0.65 * (0.5 + 0.5 * math.sin((v * 3 + s.phase) * 2 * math.pi));
      final p = Offset(s.x * size.width, s.y * size.height);
      // Logonun tam arkasındaki ışıklar daha silik.
      final near = ((p - c).distance / (logo * 0.7)).clamp(0.25, 1.0);
      final alpha = 0.55 * tw * lightsIn * near;
      final base = s.gold ? Brand.gold : Colors.white;
      canvas.drawCircle(p, s.r, paint..color = base.withValues(alpha: alpha));
      if (s.r > 1.7) {
        paint
          ..strokeWidth = 0.6
          ..color = base.withValues(alpha: alpha * 0.6);
        final l = s.r * 2.6 * tw;
        canvas.drawLine(p.translate(-l, 0), p.translate(l, 0), paint);
        canvas.drawLine(p.translate(0, -l), p.translate(0, l), paint);
      }
    }

    final wheelIn = Curves.easeOutCubic.transform((v / 0.5).clamp(0.0, 1.0));
    final rot = -math.pi / 6 * (1 - Curves.easeOutCubic.transform(v)) + v * math.pi / 40;
    final outer = logo * 0.93;
    final inner = outer * 0.86;
    final alpha = 0.30 * wheelIn;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(0.92 + 0.08 * wheelIn);
    canvas.rotate(rot);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..color = Brand.gold.withValues(alpha: alpha * 0.45);
    canvas.drawCircle(Offset.zero, outer * 1.06, line..strokeWidth = 0.6);
    line.color = Brand.gold.withValues(alpha: alpha);
    canvas.drawCircle(Offset.zero, outer, line..strokeWidth = 1.1);
    canvas.drawCircle(Offset.zero, inner, line..strokeWidth = 0.8);
    for (var i = 0; i < _icons.length; i++) {
      final a = i * math.pi / 6;
      final d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(d * inner, d * outer, line..strokeWidth = 0.8);
      for (var k = 1; k < 6; k++) {
        final b = a + k * math.pi / 36;
        final e = Offset(math.cos(b), math.sin(b));
        canvas.drawLine(e * outer, e * (outer - (k == 3 ? 6 : 3.5)), line..strokeWidth = 0.5);
      }
      final g = a + math.pi / 12;
      final icon = _icons[i];
      final tp = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(fontSize: logo * 0.085, height: 1, color: Brand.gold.withValues(alpha: alpha * 1.6), fontFamily: icon.fontFamily, package: icon.fontPackage),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final m = (inner + outer) / 2;
      canvas.save();
      canvas.translate(math.cos(g) * m, math.sin(g) * m);
      canvas.rotate(-rot); // simgeler dik kalsın
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
      tp.dispose();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WheelPainter o) => o.t != t || o.logo != logo || o.shift != shift;
}
