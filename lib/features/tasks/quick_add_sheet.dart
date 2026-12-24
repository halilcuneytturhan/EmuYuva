import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/errors.dart';
import '../../core/turkish.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../family/invite_sheet.dart';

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

/// "+" düğmesi: işe dokun, eklendi. Kişi ve zaman hazır gelir (ben, bugün);
/// yanlış dokunuş bildirimdeki "Geri al" ile silinir.
/// [assigneeId] verilirse pencere o kişi seçili açılır (Ailem > Görev ver).
Future<void> showAddSheet(BuildContext context, {String? assigneeId}) => showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => _QuickAddSheet(assigneeId: assigneeId),
    );

class _QuickAddSheet extends ConsumerStatefulWidget {
  const _QuickAddSheet({this.assigneeId});
  final String? assigneeId;
  @override
  ConsumerState<_QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends ConsumerState<_QuickAddSheet> {
  final _title = TextEditingController();
  late String? _who = widget.assigneeId ?? ref.read(repoProvider).currentUserId;
  QuickWhen _when = QuickWhen.today;
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _add(String householdId, String title) async {
    if (_busy || title.trim().isEmpty) return;
    setState(() => _busy = true);
    HapticFeedback.lightImpact();
    final series = quickSeries(title, _when, _who, DateTime.now());
    final repo = ref.read(repoProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    final who = (ref.read(membersProvider(householdId)).value ?? const <Member>[]).where((m) => m.userId == _who && _who != repo.currentUserId).firstOrNull;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final id = await repo.createTask(householdId, series);
      container.invalidate(tasksProvider(householdId));
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          persist: false,
          duration: const Duration(seconds: 5),
          content: Text('${series.title} eklendi · ${who == null ? '' : '${who.name} · '}${_when.label}'),
          action: SnackBarAction(
            label: 'Geri al',
            textColor: Brand.gold,
            onPressed: () async {
              // Panel kapandı; yalnız yakalanan nesneler kullanılır.
              try {
                await repo.setTaskStatus(id, TaskStatus.cancelled);
              } catch (e) {
                messenger.showSnackBar(SnackBar(content: Text(AppError.from(e).message)));
              }
              container.invalidate(tasksProvider(householdId));
            },
          ),
        ));
      if (mounted) Navigator.pop(context);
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
      if (mounted) setState(() => _busy = false);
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

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Semantics(header: true, child: Text('Yeni iş', style: context.t.headlineSmall)),
            const _SheetLabel('Kim yapacak?'),
            Wrap(spacing: 4, runSpacing: 10, children: [
              for (final m in members)
                _Person(label: m.userId == me ? 'Ben' : m.name, avatar: Avatar(m.name, size: 52), selected: _who == m.userId, onTap: () => setState(() => _who = m.userId)),
              if (members.length > 1)
                _Person(label: 'Kim isterse', icon: Icons.groups_outlined, selected: _who == null, onTap: () => setState(() => _who = null))
              else if (h.canManage)
                _Person(label: 'Aileni davet et', icon: Icons.person_add_alt_1_rounded, onTap: () => showInviteSheet(context, ref, h.id, myRole: h.myRole)),
            ]),
            const _SheetLabel('Ne zaman?'),
            Wrap(spacing: 8, children: [
              for (final w in QuickWhen.values) ChoiceChip(label: Text(w.label), selected: _when == w, onSelected: (_) => setState(() => _when = w)),
            ]),
            const _SheetLabel('Hangi iş?'),
            for (var i = 0; i < quickTasks.length; i += 2)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(child: _TaskButton(quickTasks[i], onTap: _busy ? null : () => _add(h.id, quickTasks[i].$2))),
                    const SizedBox(width: 10),
                    Expanded(child: _TaskButton(quickTasks[i + 1], onTap: _busy ? null : () => _add(h.id, quickTasks[i + 1].$2))),
                  ]),
                ),
              ),
            TextField(
              controller: _title,
              maxLength: 120,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                hintText: 'Başka bir iş yaz',
                counterText: '',
                suffixIcon: IconButton(
                  tooltip: 'Yazdığın işi ekle',
                  icon: Icon(Icons.arrow_circle_up_rounded, size: 32, color: title.isEmpty ? context.c.muted : context.c.label),
                  onPressed: title.isEmpty || _busy ? null : () => _add(h.id, title),
                ),
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (v) => _add(h.id, v),
            ),
            TextButton(
              onPressed: () => _open(title.isEmpty ? '/task/new' : '/task/new?title=${Uri.encodeQueryComponent(title)}'),
              child: const Text('Saat ve ayrıntı ekle'),
            ),
          ]),
        ),
      ),
    );
  }
}

class _SheetLabel extends StatelessWidget {
  const _SheetLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 10),
        child: Semantics(header: true, child: Text(trUpper(text), style: context.t.labelMedium)),
      );
}

/// İşi kimin yapacağı: baş harf ya da simge, altında adı; seçili olan altın halkalı.
class _Person extends StatelessWidget {
  const _Person({required this.label, required this.onTap, this.avatar, this.icon, this.selected = false});
  final String label;
  final Widget? avatar;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: SizedBox(
            width: 78,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: selected ? Brand.gold : Colors.transparent, width: 3)),
                child: avatar ??
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: context.c.panel),
                      child: Icon(icon, color: context.c.muted),
                    ),
              ),
              const SizedBox(height: 4),
              Text(label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.t.bodySmall?.copyWith(color: context.c.ink, fontWeight: selected ? FontWeight.w800 : FontWeight.w600)),
            ]),
          ),
        ),
      );
}

/// Büyük, tek dokunuşluk hazır iş düğmesi.
class _TaskButton extends StatelessWidget {
  const _TaskButton(this.task, {required this.onTap});
  final (IconData, String) task;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Material(
          color: context.c.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: context.c.line)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(children: [
                  Icon(task.$1, size: 26, color: context.c.label),
                  const SizedBox(width: 10),
                  Expanded(child: Text(task.$2, style: context.t.titleMedium)),
                ]),
              ),
            ),
          ),
        ),
      );
}
