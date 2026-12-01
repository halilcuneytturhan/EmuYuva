import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

/// EmuYuva renkleri logodan alındı: koyu bordo zemin, altın yuva yayı,
/// krem EMU harfleri. Tasarım dili EmuAstro'yu izler: sıcak kırık beyaz
/// sayfa, kalın başlıklar, mono bölüm etiketleri, sedefli renkli bantlar.
class Brand {
  static const burgundy = Color(0xFF440820); // logo zemini
  static const burgundyDeep = Color(0xFF2C0414);
  static const wine = Color(0xFF7A1636);
  static const gold = Color(0xFFF2B233);     // yuva yayı
  static const goldDeep = Color(0xFFC88A12);
  static const cream = Color(0xFFF6E7C9);    // EMU harfleri
}

/// Tema renk jetonları. Açık ve koyu tema aynı karakteri taşır.
@immutable
class EmuColors extends ThemeExtension<EmuColors> {
  const EmuColors({
    required this.page,
    required this.surface,
    required this.panel,
    required this.ink,
    required this.muted,
    required this.label,
    required this.line,
    required this.button,
    required this.onButton,
    required this.danger,
    required this.success,
  });

  final Color page, surface, panel, ink, muted, label, line, button, onButton, danger, success;

  static const light = EmuColors(
    page: Color(0xFFFBF7F2),
    surface: Colors.white,
    panel: Color(0xFFF4EDE6),
    ink: Color(0xFF1E0A12),
    muted: Color(0xFF6E5F64), // 5.6:1 sayfa üzerinde
    label: Color(0xFF8A1E44),
    line: Color(0xFFEADFD7),
    button: Brand.burgundy,
    onButton: Brand.cream,
    danger: Color(0xFFB3261E),
    success: Color(0xFF2F6A4F),
  );

  static const dark = EmuColors(
    page: Color(0xFF130A0E),
    surface: Color(0xFF21141A),
    panel: Color(0xFF2A1A21),
    ink: Color(0xFFF7EDE6),
    muted: Color(0xFFBBA9AF),
    label: Brand.gold,
    line: Color(0xFF3A2830),
    button: Brand.gold,
    onButton: Color(0xFF2C0414),
    danger: Color(0xFFF2B8B5),
    success: Color(0xFF9DD6B4),
  );

  @override
  EmuColors copyWith() => this;

  @override
  EmuColors lerp(ThemeExtension<EmuColors>? other, double t) {
    if (other is! EmuColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return EmuColors(
      page: l(page, other.page), surface: l(surface, other.surface), panel: l(panel, other.panel),
      ink: l(ink, other.ink), muted: l(muted, other.muted), label: l(label, other.label),
      line: l(line, other.line), button: l(button, other.button), onButton: l(onButton, other.onButton),
      danger: l(danger, other.danger), success: l(success, other.success),
    );
  }
}

extension EmuTheme on BuildContext {
  EmuColors get c => Theme.of(this).extension<EmuColors>()!;
  TextTheme get t => Theme.of(this).textTheme;
}

/// Bant paletleri (EmuAstro'daki sedefli kartların EmuYuva karşılığı).
class Band {
  const Band(this.top, this.bottom, this.sheen, this.onColor);
  final Color top, bottom, sheen, onColor;

  static const burgundy = Band(Color(0xFF7A1636), Color(0xFF440820), Color(0xFFE79AB0), Brand.cream);
  static const gold = Band(Color(0xFFF6C24E), Color(0xFFE09A18), Color(0xFFFFE9A8), Color(0xFF2C0414));
  static const plum = Band(Color(0xFF8E3561), Color(0xFF5E1B3F), Color(0xFFEBB2CC), Colors.white);
  static const olive = Band(Color(0xFF4F7A5E), Color(0xFF2F5640), Color(0xFFB4D6BF), Colors.white);
  static const ink = Band(Color(0xFF3A2830), Color(0xFF21141A), Color(0xFF8D6F7A), Brand.cream);
}

const _sans = 'Figtree';
const _display = 'InterTight';
const mono = 'PlexMono';

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final c = dark ? EmuColors.dark : EmuColors.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: Brand.burgundy,
    brightness: brightness,
  ).copyWith(
    primary: c.button,
    onPrimary: c.onButton,
    secondary: Brand.gold,
    onSecondary: Brand.burgundyDeep,
    surface: c.page,
    onSurface: c.ink,
    error: c.danger,
    outline: c.line,
  );

  final text = TextTheme(
    // Büyük başlık: kalın ama ekranı kaplamayan boyut
    headlineMedium: TextStyle(fontFamily: _display, fontWeight: FontWeight.w900, fontSize: 28, height: 1.1, letterSpacing: -0.6, color: c.ink),
    headlineSmall: TextStyle(fontFamily: _display, fontWeight: FontWeight.w800, fontSize: 22, height: 1.15, letterSpacing: -0.3, color: c.ink),
    titleLarge: TextStyle(fontFamily: _sans, fontWeight: FontWeight.w700, fontSize: 18, color: c.ink),
    titleMedium: TextStyle(fontFamily: _sans, fontWeight: FontWeight.w700, fontSize: 16, color: c.ink),
    titleSmall: TextStyle(fontFamily: _sans, fontWeight: FontWeight.w600, fontSize: 14, color: c.ink),
    bodyLarge: TextStyle(fontFamily: _sans, fontSize: 16, height: 1.45, color: c.ink),
    bodyMedium: TextStyle(fontFamily: _sans, fontSize: 14.5, height: 1.45, color: c.ink),
    bodySmall: TextStyle(fontFamily: _sans, fontSize: 13, height: 1.4, color: c.muted),
    labelLarge: TextStyle(fontFamily: _sans, fontWeight: FontWeight.w700, fontSize: 15, color: c.ink),
    labelMedium: TextStyle(fontFamily: mono, fontWeight: FontWeight.w700, fontSize: 11.5, letterSpacing: 1.2, color: c.label),
    labelSmall: TextStyle(fontFamily: _sans, fontWeight: FontWeight.w800, fontSize: 11, letterSpacing: 0.4, color: c.label),
  );

  final radius = BorderRadius.circular(18);
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.page,
    fontFamily: _sans,
    textTheme: text,
    extensions: [c],
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: c.page,
      surfaceTintColor: Colors.transparent,
      foregroundColor: c.ink,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.button,
        foregroundColor: c.onButton,
        minimumSize: const Size(64, 52),
        shape: const StadiumBorder(),
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.ink,
        minimumSize: const Size(64, 52),
        side: BorderSide(color: c.line, width: 1.4),
        shape: const StadiumBorder(),
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: c.label, minimumSize: const Size(48, 48), textStyle: text.labelLarge),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: c.line)),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: c.line)),
      focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: c.label, width: 1.6)),
      labelStyle: TextStyle(color: c.muted),
      hintStyle: TextStyle(color: c.muted),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.panel,
      selectedColor: dark ? Brand.gold : Brand.burgundy,
      labelStyle: TextStyle(fontFamily: _sans, fontWeight: FontWeight.w600, color: c.ink),
      secondaryLabelStyle: TextStyle(fontFamily: _sans, fontWeight: FontWeight.w700, color: c.onButton),
      side: BorderSide.none,
      shape: const StadiumBorder(),
      showCheckmark: false,
    ),
    dividerTheme: DividerThemeData(color: c.line, space: 1),
    listTileTheme: ListTileThemeData(iconColor: c.muted, minVerticalPadding: 10),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? c.panel : Brand.burgundyDeep,
      contentTextStyle: TextStyle(fontFamily: _sans, color: dark ? c.ink : Brand.cream),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.page,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    ),
    dialogTheme: DialogThemeData(backgroundColor: c.page, shape: RoundedRectangleBorder(borderRadius: radius)),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
  );
}
