import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/theme.dart';
import 'errors.dart';
import 'turkish.dart';

const kSide = 20.0;

/// EmuAstro'daki mono bölüm etiketi: "BUGÜN SENDE".
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(kSide, 22, kSide, 10),
        child: SizedBox(
          width: double.infinity,
          // Büyük yazıda sığmayan ek, başlığın altına geçer.
          child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, children: [
            Semantics(header: true, child: Text(trUpper(text), style: context.t.labelMedium)),
            ?trailing,
          ]),
        ),
      );
}

/// Sedefli renkli bant kartı (EmuAstro "band" dili).
class BandCard extends StatelessWidget {
  const BandCard({super.key, required this.band, required this.child, this.onTap, this.semanticLabel, this.padding = const EdgeInsets.all(18)});
  final Band band;
  final Widget child;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(26);
    return Semantics(
      button: onTap != null,
      label: semanticLabel,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [BoxShadow(color: band.bottom.withValues(alpha: 0.28), blurRadius: 22, offset: const Offset(0, 10))],
        ),
        child: Material(
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          color: band.bottom,
          child: InkWell(
            onTap: onTap,
            child: CustomPaint(
              painter: _SheenPainter(band),
              child: Padding(
                padding: padding,
                child: DefaultTextStyle.merge(style: TextStyle(color: band.onColor), child: IconTheme.merge(data: IconThemeData(color: band.onColor), child: child)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SheenPainter extends CustomPainter {
  _SheenPainter(this.band);
  final Band band;

  @override
  void paint(Canvas canvas, Size s) {
    final r = Offset.zero & s;
    canvas.drawRect(r, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [band.top, band.bottom]).createShader(r));
    // Sağ üstte yumuşak sedef ışığı
    final c = Offset(s.width * 0.82, s.height * 0.05);
    canvas.drawCircle(
      c,
      math.max(s.width, s.height) * 0.6,
      Paint()..shader = RadialGradient(colors: [band.sheen.withValues(alpha: 0.35), band.sheen.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: c, radius: math.max(s.width, s.height) * 0.6)),
    );
  }

  @override
  bool shouldRepaint(_SheenPainter old) => old.band != band;
}

/// Sade yüzey kartı: yalnız anlamlı bilgi grupları için.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: context.c.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: context.c.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      );
}

// ------------------------------------------------------------------ durumlar

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});
  @override
  Widget build(BuildContext context) => Center(
        child: Semantics(label: 'Yükleniyor', child: CircularProgressIndicator(color: context.c.label, strokeWidth: 2.6)),
      );
}

/// Boş, hata, yetki yok, silinmiş, çevrimdışı, oturum doldu durumları.
class StateView extends StatelessWidget {
  const StateView({super.key, required this.icon, required this.title, this.body, this.action, this.actionLabel});
  final IconData icon;
  final String title;
  final String? body;
  final VoidCallback? action;
  final String? actionLabel;

  factory StateView.error(Object error, {VoidCallback? onRetry}) {
    final e = AppError.from(error);
    if (e.isOffline) {
      return StateView(icon: Icons.cloud_off_rounded, title: 'Çevrimdışısın', body: 'Bu içerik henüz cihazına kaydedilmemiş. Bağlantı gelince tekrar dene.', action: onRetry, actionLabel: 'Tekrar dene');
    }
    if (e.isForbidden) {
      return const StateView(icon: Icons.lock_outline_rounded, title: 'Erişimin yok', body: 'Bu içerik seninle paylaşılmamış ya da erişimin kaldırılmış.');
    }
    if (e.isNotFound) {
      return const StateView(icon: Icons.delete_outline_rounded, title: 'İçerik bulunamadı', body: 'Bu içerik silinmiş ya da artık erişemiyorsun.');
    }
    if (e.isSessionExpired) {
      return const StateView(icon: Icons.timer_off_outlined, title: 'Oturumun doldu', body: 'Lütfen yeniden giriş yap.');
    }
    return StateView(icon: Icons.error_outline_rounded, title: 'Yüklenemedi', body: e.message, action: onRetry, actionLabel: 'Tekrar dene');
  }

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 64, height: 64,
              decoration: BoxDecoration(color: context.c.panel, shape: BoxShape.circle),
              child: Icon(icon, size: 30, color: context.c.label),
            ),
            const SizedBox(height: 16),
            Text(title, style: context.t.titleLarge, textAlign: TextAlign.center),
            if (body != null) ...[
              const SizedBox(height: 8),
              Text(body!, style: context.t.bodyMedium?.copyWith(color: context.c.muted), textAlign: TextAlign.center),
            ],
            if (action != null) ...[
              const SizedBox(height: 20),
              FilledButton(onPressed: action, child: Text(actionLabel ?? 'Devam')),
            ],
          ]),
        ),
      );
}

/// AsyncValue için ortak yükleniyor/hata/veri sarmalayıcısı.
class AsyncBody<T> extends StatelessWidget {
  const AsyncBody({super.key, required this.value, required this.builder, this.onRetry});
  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => value.when(
        data: builder,
        error: (e, _) => StateView.error(e, onRetry: onRetry),
        loading: () => const LoadingView(),
      );
}

void showSnack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

void showError(BuildContext context, Object e) => showSnack(context, AppError.from(e).message);

/// Çift gönderimi engelleyen buton: işlem sürerken devre dışı ve gösterge döner.
class BusyButton extends StatefulWidget {
  const BusyButton({super.key, required this.label, required this.onPressed, this.icon, this.trailingIcon, this.outlined = false, this.danger = false});
  final String label;
  final Future<void> Function()? onPressed;
  final IconData? icon, trailingIcon;
  final bool outlined, danger;

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = _busy
        ? SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: widget.danger ? context.c.danger : (widget.outlined ? context.c.label : context.c.onButton)))
        : Row(mainAxisSize: MainAxisSize.min, children: [
            if (widget.icon != null) ...[Icon(widget.icon, size: 20), const SizedBox(width: 8)],
            Flexible(child: Text(widget.label, overflow: TextOverflow.ellipsis)),
            if (widget.trailingIcon != null) ...[const SizedBox(width: 12), Icon(widget.trailingIcon, size: 24)],
          ]);
    final onPressed = widget.onPressed == null || _busy ? null : _run;
    return Semantics(
      liveRegion: _busy,
      label: _busy ? '${widget.label}, işleniyor' : null,
      child: widget.outlined ? OutlinedButton(onPressed: onPressed, child: child) : FilledButton(
              style: widget.danger ? FilledButton.styleFrom(backgroundColor: context.c.danger, foregroundColor: Colors.white) : null,
              onPressed: onPressed,
              child: child,
            ),
    );
  }
}

/// Yuvarlak ikon düğmesi (en az 48 dp dokunma alanı).
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({super.key, required this.icon, required this.label, required this.onPressed, this.badge = false});
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool badge;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: Tooltip(
          message: label,
          child: InkResponse(
            onTap: onPressed,
            radius: 28,
            child: SizedBox.square(
              dimension: 48,
              child: Stack(alignment: Alignment.center, children: [
                Container(
                  width: 42, height: 42,
                  decoration: BoxDecoration(color: context.c.surface, shape: BoxShape.circle, border: Border.all(color: context.c.line)),
                  child: Icon(icon, size: 21, color: context.c.ink),
                ),
                if (badge)
                  Positioned(right: 6, top: 6, child: Container(width: 10, height: 10, decoration: BoxDecoration(color: Brand.gold, shape: BoxShape.circle, border: Border.all(color: context.c.page, width: 2)))),
              ]),
            ),
          ),
        ),
      );
}

/// Küçük kişi baş harfi rozeti.
class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 36});
  final String name;
  final double size;

  // Kişiler renginden de ayırt edilsin; renk ada göre hep aynıdır.
  static const _colors = [
    (Color(0xFFF2D9A0), Color(0xFF5B3A00)),
    (Color(0xFFF3CBD6), Color(0xFF7A1636)),
    (Color(0xFFCFE3D7), Color(0xFF234F3B)),
    (Color(0xFFD5DAF0), Color(0xFF2B3470)),
    (Color(0xFFEBD3EE), Color(0xFF5E1B63)),
  ];

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _colors[name.trim().codeUnits.fold(0, (a, b) => (a * 5 + b) % 9973) % _colors.length];
    final letter = name.trim().isEmpty ? '?' : trUpper(name.trim().characters.first);
    return ExcludeSemantics(
      child: Container(
        width: size, height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: bg),
        child: Text(letter, textScaler: TextScaler.noScaling, style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: size * 0.42)),
      ),
    );
  }
}

/// Kaydedilmemiş değişiklik uyarısı.
Future<bool> confirmDiscard(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Değişiklikler kaydedilmedi'),
        content: const Text('Çıkarsan yaptığın değişiklikler kaybolacak.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Düzenlemeye dön')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Çık')),
        ],
      ),
    ) ??
    false;

Future<bool> confirm(BuildContext context, String title, String body, {String ok = 'Onayla', bool destructive = false}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            style: destructive ? TextButton.styleFrom(foregroundColor: context.c.danger) : null,
            child: Text(ok),
          ),
        ],
      ),
    ) ??
    false;

/// İsteğe bağlı alanları varsayılan olarak gizler; formlar ilk bakışta sade kalır.
class MoreOptions extends StatelessWidget {
  const MoreOptions({super.key, required this.children, this.title = 'Daha fazla seçenek', this.subtitle, this.icon = Icons.tune_rounded, this.initiallyExpanded = false});
  final List<Widget> children;
  final String title;
  final String? subtitle;
  final IconData icon;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) => Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Material(
            color: Color.alphaBlend(Brand.gold.withValues(alpha: 0.12), context.c.surface),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: Brand.gold.withValues(alpha: 0.45))),
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              initiallyExpanded: initiallyExpanded,
              tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              childrenPadding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              leading: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: Brand.gold, borderRadius: BorderRadius.circular(13)),
                child: Icon(icon, size: 22, color: Brand.burgundyDeep),
              ),
              title: Text(title, style: context.t.titleMedium),
              subtitle: subtitle == null ? null : Text(subtitle!, style: context.t.bodySmall),
              children: children,
            ),
          ),
        ),
      );
}
