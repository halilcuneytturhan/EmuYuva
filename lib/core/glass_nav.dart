import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../app/theme.dart';

class NavEntry {
  const NavEntry(this.icon, this.selectedIcon, this.label);
  final IconData icon, selectedIcon;
  final String label;
}

/// EmuFit'teki alt menünün EmuYuva sürümü: kenardan içeride yüzen buzlu
/// cam kapsül, ikon + sekme adı ve seçili sekmenin arkasında kayan hap.
/// Sağında belirgin "Ekle" düğmesi durur; ne eklediği sekmeye göre değişir.
class GlassNavBar extends StatelessWidget {
  const GlassNavBar({super.key, required this.items, required this.selectedIndex, required this.onSelected, required this.onAdd, required this.addLabel});

  final List<NavEntry> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onAdd;
  final String addLabel;

  static const double barHeight = 62;
  static const double _inset = 6;

  /// İçeriğin altta kalmaması için gereken boşluk.
  static double reservedHeight(BuildContext context) => barHeight + 16 + MediaQuery.paddingOf(context).bottom;

  static const List<double> _vibrancy = <double>[
    1.4724, -0.4291, -0.0433, 0, 0, //
    -0.1276, 1.1709, -0.0433, 0, 0, //
    -0.1276, -0.4291, 1.5567, 0, 0, //
    0, 0, 0, 1, 0,
  ];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = dark ? Colors.white : const Color(0xFF1E0A12);
    final pill = dark ? Colors.white.withValues(alpha: 0.13) : Brand.burgundy.withValues(alpha: 0.08);
    final radius = BorderRadius.circular(barHeight / 2);
    // Büyük yazı ayarında da çubuk sabit yükseklikte kalır (ikonlar ölçeklenmez).
    return MediaQuery.withNoTextScaling(
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 16, 8),
          child: Row(children: [
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  boxShadow: [if (!dark) BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 18, offset: const Offset(0, 4))],
                ),
                child: ClipRRect(
                  borderRadius: radius,
                  child: BackdropFilter(
                    filter: ImageFilter.compose(outer: const ColorFilter.matrix(_vibrancy), inner: ImageFilter.blur(sigmaX: 6, sigmaY: 6)),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: dark ? const Color(0xFF2C1C22).withValues(alpha: 0.55) : Colors.white.withValues(alpha: 0.62),
                        borderRadius: radius,
                        border: Border.all(color: dark ? Colors.white.withValues(alpha: 0.08) : Colors.white.withValues(alpha: 0.7)),
                      ),
                      child: SizedBox(
                        height: barHeight,
                        child: Padding(
                          padding: const EdgeInsets.all(_inset),
                          child: LayoutBuilder(builder: (context, c) {
                            final w = c.maxWidth / items.length;
                            final pillW = w * 0.86;
                            return Stack(children: [
                              AnimatedPositioned(
                                duration: const Duration(milliseconds: 340),
                                curve: Curves.easeOutCubic,
                                left: (w * (selectedIndex + 0.5) - pillW / 2).clamp(0.0, c.maxWidth - pillW),
                                top: 0,
                                bottom: 0,
                                width: pillW,
                                child: DecoratedBox(decoration: BoxDecoration(color: pill, borderRadius: BorderRadius.circular(barHeight))),
                              ),
                              Row(children: [
                                for (var i = 0; i < items.length; i++)
                                  Expanded(
                                    child: _NavButton(
                                      entry: items[i],
                                      selected: i == selectedIndex,
                                      color: fg,
                                      position: '${i + 1} / ${items.length}',
                                      onTap: () {
                                        if (i != selectedIndex) HapticFeedback.selectionClick();
                                        onSelected(i);
                                      },
                                    ),
                                  ),
                              ]),
                            ]);
                          }),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            _AddButton(onTap: onAdd, label: addLabel, dark: dark),
          ]),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.entry, required this.selected, required this.color, required this.onTap, required this.position});
  final NavEntry entry;
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  final String position;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: '${entry.label}, sekme $position',
        excludeSemantics: true,
        child: InkResponse(
          onTap: onTap,
          radius: 30,
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Icon(selected ? entry.selectedIcon : entry.icon, key: ValueKey(selected), size: 24, color: color.withValues(alpha: selected ? 1 : 0.7)),
              ),
              const SizedBox(height: 2),
              Text(entry.label, maxLines: 1, style: TextStyle(fontSize: 12, height: 1.15, fontWeight: selected ? FontWeight.w800 : FontWeight.w600, color: color.withValues(alpha: selected ? 1 : 0.75))),
            ]),
          ),
        ),
      );
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap, required this.label, required this.dark});
  final VoidCallback onTap;
  final String label;
  final bool dark;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: Material(
          shape: const CircleBorder(),
          elevation: 0,
          color: Colors.transparent,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Ink(
              width: GlassNavBar.barHeight,
              height: GlassNavBar.barHeight,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF6C24E), Brand.goldDeep]),
                boxShadow: [BoxShadow(color: Brand.gold.withValues(alpha: dark ? 0.25 : 0.45), blurRadius: 18, offset: const Offset(0, 6))],
              ),
              child: const Icon(Icons.add_rounded, size: 32, color: Brand.burgundyDeep),
            ),
          ),
        ),
      );
}
