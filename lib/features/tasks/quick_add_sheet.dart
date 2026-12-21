import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/config.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/errors.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';

/// Hazır işler: yazı yazmadan, tek dokunuşla seçilir.
const quickTasks = <(IconData, String)>[
  (Icons.delete_outline_rounded, 'Çöpü çıkar'),
  (Icons.countertops_outlined, 'Bulaşık'),
  (Icons.local_laundry_service_outlined, 'Çamaşır'),
  (Icons.cleaning_services_outlined, 'Temizlik'),
  (Icons.shopping_basket_outlined, 'Market'),
  (Icons.soup_kitchen_outlined, 'Yemek yap'),
  (Icons.receipt_long_outlined, 'Fatura öde'),
  (Icons.local_florist_outlined, 'Çiçekleri sula'),
];

enum QuickWhen {
  today('Bugün'),
  tomorrow('Yarın'),
  daily('Her gün'),
  weekly('Her hafta');

  const QuickWhen(this.label);
  final String label;
}

/// Hızlı seçimden iş düzenini kurar; testlerle doğrulanır.
TaskSeries quickSeries(String title, QuickWhen when, String? assigneeId, DateTime now) {
  final today = dateOnly(now);
  return TaskSeries(
    id: '',
    title: title.trim(),
    recurrence: switch (when) { QuickWhen.daily => Recurrence.daily, QuickWhen.weekly => Recurrence.weekly, _ => Recurrence.once },
    assigneeId: assigneeId,
    startsOn: when == QuickWhen.tomorrow ? DateTime(today.year, today.month, today.day + 1) : today,
  );
}

/// "+" düğmesi: işi seç → Ekle. Kişi ve zaman hazır gelir (ben, bugün).
Future<void> showAddSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => const _QuickAddSheet(),
    );

class _QuickAddSheet extends ConsumerStatefulWidget {
  const _QuickAddSheet();
  @override
  ConsumerState<_QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends ConsumerState<_QuickAddSheet> {
  final _title = TextEditingController();
  late String? _who = ref.read(repoProvider).currentUserId;
  QuickWhen _when = QuickWhen.today;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _pick(String title) {
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    setState(() => _title.text = title);
  }

  Future<void> _add(String householdId) async {
    final series = quickSeries(_title.text, _when, _who, DateTime.now());
    try {
      await ref.read(repoProvider).createTask(householdId, series);
      refreshHousehold(ref, householdId);
      if (!mounted) return;
      showSnack(context, '${series.title} eklendi · ${_when.label}');
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      // Hata bildirimi panelin arkasında kalmasın.
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Eklenemedi'),
          content: Text(AppError.from(e).message),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Tamam'))],
        ),
      );
    }
  }

  void _open(String route) {
    final router = GoRouter.of(context);
    Navigator.pop(context);
    router.push(route);
  }

  @override
  Widget build(BuildContext context) {
    final h = ref.watch(activeHouseholdProvider).value;
    if (h == null) return const SizedBox(height: 240, child: LoadingView());
    final members = ref.watch(membersProvider(h.id)).value ?? const <Member>[];
    final me = ref.watch(repoProvider).currentUserId;
    final title = _title.text.trim();

    Widget label(String text) => Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 10),
          child: Semantics(header: true, child: Text(text, style: context.t.titleMedium)),
        );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: kSide),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Semantics(header: true, child: Text('Ne yapılacak?', style: context.t.headlineSmall)),
                const SizedBox(height: 14),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final (icon, name) in quickTasks)
                    ChoiceChip(
                      avatar: Icon(icon, size: 20, color: title == name ? context.c.onButton : context.c.label),
                      label: Text(name),
                      selected: title == name,
                      onSelected: (_) => _pick(name),
                    ),
                ]),
                const SizedBox(height: 12),
                TextField(
                  controller: _title,
                  maxLength: 120,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(hintText: 'Ya da kendin yaz', counterText: ''),
                  onChanged: (_) => setState(() {}),
                ),
                if (members.length > 1) ...[
                  label('Kim yapacak?'),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final m in members)
                      ChoiceChip(label: Text(m.userId == me ? 'Ben' : m.name), selected: _who == m.userId, onSelected: (_) => setState(() => _who = m.userId)),
                    ChoiceChip(label: const Text('Fark etmez'), selected: _who == null, onSelected: (_) => setState(() => _who = null)),
                  ]),
                ],
                label('Ne zaman?'),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final w in QuickWhen.values) ChoiceChip(label: Text(w.label), selected: _when == w, onSelected: (_) => setState(() => _when = w)),
                ]),
                const SizedBox(height: 8),
                Wrap(spacing: 4, children: [
                  TextButton(
                    onPressed: () => _open(title.isEmpty ? '/task/new' : '/task/new?title=${Uri.encodeQueryComponent(title)}'),
                    child: const Text('Saat ve ayrıntı ekle'),
                  ),
                  TextButton(onPressed: () => _open('/guide/new'), child: const Text('Rehber yaz')),
                  if (AppConfig.aiEnabled) TextButton(onPressed: () => _open('/guide/voice'), child: const Text('Sesle anlat')),
                ]),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(kSide, 8, kSide, 12),
            child: BusyButton(label: 'Ekle', onPressed: title.isEmpty ? null : () => _add(h.id)),
          ),
        ]),
      ),
    );
  }
}
