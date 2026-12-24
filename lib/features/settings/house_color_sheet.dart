import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/widgets.dart';

/// Yuva rengini seçtirir; seçim bütün ailede geçerlidir.
Future<void> showHouseColorSheet(BuildContext context) =>
    showModalBottomSheet(context: context, isScrollControlled: true, useRootNavigator: true, builder: (_) => const _HouseColorSheet());

class _HouseColorSheet extends ConsumerStatefulWidget {
  const _HouseColorSheet();
  @override
  ConsumerState<_HouseColorSheet> createState() => _HouseColorSheetState();
}

class _HouseColorSheetState extends ConsumerState<_HouseColorSheet> {
  bool _busy = false;

  void _openPlan() {
    final router = GoRouter.of(context);
    Navigator.pop(context);
    router.push('/settings/subscription');
  }

  Future<void> _pick(String householdId, HouseColor color) async {
    if (_busy) return;
    setState(() => _busy = true);
    HapticFeedback.selectionClick();
    try {
      await ref.read(repoProvider).setHouseholdColor(householdId, color.wire);
      ref.invalidate(householdsProvider);
      await ref.read(householdsProvider.future);
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final h = ref.watch(activeHouseholdProvider).value;
    if (h == null) return const SizedBox(height: 200, child: LoadingView());
    final open = familyFeatures(h, ref.watch(appModeProvider));
    final current = ref.watch(houseColorProvider);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, kSide),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Yuva rengi', style: context.t.headlineSmall),
          const SizedBox(height: 6),
          Text('Seçtiğin renk yuvadaki herkesin uygulamasında görünür.', style: context.t.bodyMedium?.copyWith(color: context.c.muted)),
          const SizedBox(height: 18),
          Wrap(alignment: WrapAlignment.spaceBetween, runSpacing: 14, children: [
            for (final c in HouseColor.values)
              Semantics(
                button: true,
                selected: c == current,
                label: c.label,
                excludeSemantics: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => open ? _pick(h.id, c) : _openPlan(),
                  child: SizedBox(
                    width: 100,
                    child: Column(children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [c.band.top, c.band.bottom]),
                          border: Border.all(color: c == current ? Brand.gold : context.c.line, width: c == current ? 4 : 1),
                        ),
                        child: c == current ? const Icon(Icons.check_rounded, color: Colors.white, size: 28) : null,
                      ),
                      const SizedBox(height: 6),
                      Text(c.label, textAlign: TextAlign.center, style: context.t.bodySmall?.copyWith(color: context.c.ink, fontWeight: c == current ? FontWeight.w800 : FontWeight.w600)),
                    ]),
                  ),
                ),
              ),
          ]),
          if (!open) ...[
            const SizedBox(height: 20),
            Text('Yuva rengi EmuYuva Aile planında.', textAlign: TextAlign.center, style: context.t.bodyMedium),
            const SizedBox(height: 10),
            FilledButton(onPressed: _openPlan, child: const Text('Planı incele')),
          ],
        ]),
      ),
    );
  }
}
