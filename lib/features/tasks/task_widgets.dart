import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/turkish.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/recurrence.dart';
import '../../data/task_order.dart';

/// İş kartı: solda tik, sağda kimin işi olduğu ve sürükleme tutamağı.
/// Biten iş kaybolmaz; yeşil tik ve ince çizgiyle yerinde durur, tike yeniden
/// dokununca geri açılır.
class TaskTile extends ConsumerStatefulWidget {
  const TaskTile({super.key, required this.task, required this.householdId, this.dragIndex});
  final TaskItem task;
  final String householdId;

  /// Verilirse tutamak görünür.
  final int? dragIndex;

  @override
  ConsumerState<TaskTile> createState() => _TaskTileState();
}

class _TaskTileState extends ConsumerState<TaskTile> {
  bool? _pending; // sunucu yanıtı gelene kadar gösterilen durum

  Future<void> _toggle(bool done) async {
    if (_pending != null) return;
    setState(() => _pending = !done);
    await toggleTask(context, ref, widget.task, widget.householdId, done: !done);
    if (mounted) setState(() => _pending = null);
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final members = ref.watch(membersProvider(widget.householdId)).value ?? const [];
    final me = ref.watch(repoProvider).currentUserId;
    final who = members.where((m) => m.userId == task.assigneeId).map((m) => m.name).firstOrNull;
    final today = DateTime.now();
    final done = _pending ?? task.status == TaskStatus.done;
    final overdue = !done && task.isOverdue(today);
    final sub = [
      trDayLabel(task.dueOn, today) + (task.series.dueTime != null ? ' ${task.series.dueTime}' : ''),
      if (overdue) 'Gecikti',
      if (task.assigneeId == null) 'Kim isterse' else if (task.assigneeId != me && who != null) who,
      if (task.series.recurrence != Recurrence.once) recurrenceLabel(task.series),
      if (task.pendingSync) 'Gönderilmeyi bekliyor',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, 8),
      child: Material(
        color: context.c.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: context.c.line)),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.only(left: 4, right: 6),
          horizontalTitleGap: 6,
          leading: Semantics(
            label: done ? 'Tamamlandı, geri almak için dokun' : 'Tamamlandı olarak işaretle',
            checked: done,
            child: IconButton(
              iconSize: 32,
              icon: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Icon(done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                    key: ValueKey(done), color: done ? context.c.success : (overdue ? context.c.danger : context.c.muted)),
              ),
              onPressed: task.status == TaskStatus.cancelled ? null : () => _toggle(done),
            ),
          ),
          title: Text(
            task.series.title,
            style: context.t.titleMedium?.copyWith(
              color: done ? context.c.muted : null,
              decoration: done ? TextDecoration.lineThrough : null,
              decorationColor: context.c.muted,
              decorationThickness: 0.6,
            ),
          ),
          subtitle: Text(sub, style: context.t.bodySmall?.copyWith(color: overdue ? context.c.danger : null)),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            if (task.series.priority == 2 && !done) Semantics(label: 'Yüksek öncelik', child: const Icon(Icons.priority_high_rounded, size: 20, color: Brand.goldDeep)),
            if (who != null) Avatar(who, size: 30),
            if (widget.dragIndex != null)
              ReorderableDragStartListener(
                index: widget.dragIndex!,
                child: Semantics(
                  label: 'Sırayı değiştir',
                  child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12), child: Icon(Icons.drag_indicator_rounded, size: 22, color: context.c.muted.withValues(alpha: 0.6))),
                ),
              )
            else
              const SizedBox(width: 8),
          ]),
          onTap: () => context.push('/tasks/${task.id}'),
        ),
      ),
    );
  }
}

/// Sürüklenerek sıralanan iş listesi. [personal]: sıra yalnız bu kişinindir;
/// değilse bütün ailede değişir.
class TaskListSliver extends ConsumerStatefulWidget {
  const TaskListSliver({super.key, required this.tasks, required this.householdId, this.personal = false});
  final List<TaskItem> tasks;
  final String householdId;
  final bool personal;

  @override
  ConsumerState<TaskListSliver> createState() => _TaskListSliverState();
}

class _TaskListSliverState extends ConsumerState<TaskListSliver> {
  List<String>? _moved; // kaydedilene kadar bırakılan yerde dursun

  List<TaskItem> get _shown {
    final m = _moved;
    if (m == null) return widget.tasks;
    int at(TaskItem t) => m.contains(t.id) ? m.indexOf(t.id) : m.length;
    return [...widget.tasks]..sort((a, b) => at(a).compareTo(at(b)));
  }

  Future<void> _reorder(int from, int to) async {
    final list = _shown;
    list.insert(to, list.removeAt(from));
    setState(() => _moved = [for (final t in list) t.id]);
    HapticFeedback.selectionClick();
    final moved = [for (final t in list) t.series.id];
    final h = widget.householdId;
    try {
      if (widget.personal) {
        final current = ref.read(myTaskOrderProvider(h)).value ?? const <String>[];
        await ref.read(myTaskOrderProvider(h).notifier).save(mergeOrder(current, moved));
      } else {
        final all = sortTasks((ref.read(tasksProvider(h)).value ?? widget.tasks).where((t) => t.status != TaskStatus.cancelled));
        await ref.read(repoProvider).setTaskOrder(h, mergeOrder([for (final t in all) t.series.id], moved));
        if (!mounted) return;
        ref.invalidate(tasksProvider(h));
        await ref.read(tasksProvider(h).future);
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (mounted) setState(() => _moved = null);
  }

  @override
  Widget build(BuildContext context) {
    final list = _shown;
    final canDrag = list.length > 1 && _moved == null;
    return SliverReorderableList(
      itemCount: list.length,
      onReorderItem: _reorder,
      proxyDecorator: (child, _, _) => Material(type: MaterialType.transparency, child: child),
      itemBuilder: (context, i) {
        final tile = TaskTile(task: list[i], householdId: widget.householdId, dragIndex: list.length > 1 ? i : null);
        // Tutamak hemen, kartın kalanı basılı tutunca sürüklenir.
        return ReorderableDelayedDragStartListener(key: ValueKey(list[i].id), index: i, enabled: canDrag, child: tile);
      },
    );
  }
}

/// İşi tamamlar ya da geri açar. Sonuç listede görünür; ayrıca bildirim çıkmaz.
Future<void> toggleTask(BuildContext context, WidgetRef ref, TaskItem task, String householdId, {required bool done}) async {
  HapticFeedback.lightImpact();
  final container = ProviderScope.containerOf(context, listen: false);
  final repo = ref.read(repoProvider);
  try {
    await (done ? repo.completeTask(task.id) : repo.setTaskStatus(task.id, TaskStatus.open));
    container.invalidate(activityProvider(householdId));
    container.invalidate(doneInMonthProvider);
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
  try {
    container.invalidate(tasksProvider(householdId));
    await container.read(tasksProvider(householdId).future);
  } catch (_) {} // liste kendi hata durumunu gösterir
}

/// Gelen devir isteği kartı: kabul et / reddet.
class HandoverCard extends ConsumerWidget {
  const HandoverCard({super.key, required this.handover, required this.fromName, required this.householdId});
  final Handover handover;
  final String fromName;
  final String householdId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => BandCard(
        band: Band.gold,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('DEVİR İSTEĞİ', style: TextStyle(fontFamily: mono, fontWeight: FontWeight.w700, fontSize: 11.5, letterSpacing: 1.3)),
          const SizedBox(height: 6),
          Text(handover.taskTitle, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          const SizedBox(height: 4),
          Text(handover.note.isEmpty ? '$fromName bu işi sana devretmek istiyor.' : '$fromName: "${handover.note}"'),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Brand.burgundyDeep, foregroundColor: Brand.cream, minimumSize: const Size(0, 46)),
                onPressed: () => _respond(context, ref, true),
                child: const Text('Devral'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: Brand.burgundyDeep, side: const BorderSide(color: Brand.burgundyDeep), minimumSize: const Size(0, 46)),
                onPressed: () => _respond(context, ref, false),
                child: const Text('Reddet'),
              ),
            ),
          ]),
        ]),
      );

  Future<void> _respond(BuildContext context, WidgetRef ref, bool accept) async {
    try {
      await ref.read(repoProvider).respondHandover(handover.id, accept);
      if (context.mounted) showSnack(context, accept ? 'İşi devraldın' : 'Devir isteği reddedildi');
    } catch (e) {
      if (context.mounted) showError(context, e);
    } finally {
      refreshHousehold(ref, householdId);
    }
  }
}

/// Devret akışı: üye seç → (gerekirse) rehber erişimi onayı → not → gönder.
Future<void> startHandover(BuildContext context, WidgetRef ref, TaskItem task, String householdId) async {
  final repo = ref.read(repoProvider);
  final members = (await ref.read(membersProvider(householdId).future)).where((m) => m.userId != repo.currentUserId).toList();
  if (!context.mounted) return;
  if (members.isEmpty) {
    showSnack(context, 'Devredebileceğin başka üye yok. Önce aileni davet et.');
    return;
  }
  final to = await showModalBottomSheet<Member>(
    context: context,
    useRootNavigator: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const SectionLabel('Kime devredilsin?'),
        for (final m in members) ListTile(leading: Avatar(m.name), title: Text(m.name), onTap: () => Navigator.pop(c, m)),
      ]),
    ),
  );
  if (to == null || !context.mounted) return;

  var shareGuide = false;
  final access = await repo.handoverAccessCheck(task.id, to.userId);
  if (!context.mounted) return;
  if (access != null && !access.recipientCanView) {
    if (!access.callerCanShare) {
      final go = await confirm(context, 'Bağlı rehber paylaşılmamış',
          '${to.name} bu işe bağlı rehberi göremiyor ve rehberi paylaşma yetkin yok. İş devredilebilir ama rehber içeriği ${to.name} ile paylaşılmaz.',
          ok: 'Yine de devret');
      if (!go) return;
    } else {
      final choice = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Rehber erişimi'),
          content: Text('Bu işe bağlı rehber şu an ${to.name} ile paylaşılmıyor. Devredince rehberi ${to.name} ile de paylaşmak ister misin?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Vazgeç')),
            TextButton(onPressed: () => Navigator.pop(c, 'no'), child: const Text('Paylaşmadan devret')),
            TextButton(onPressed: () => Navigator.pop(c, 'share'), child: const Text('Paylaş ve devret')),
          ],
        ),
      );
      if (choice == null) return;
      shareGuide = choice == 'share';
    }
  }
  if (!context.mounted) return;
  final note = TextEditingController();
  final send = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    builder: (c) => Padding(
      padding: EdgeInsets.fromLTRB(kSide, 0, kSide, MediaQuery.viewInsetsOf(c).bottom + kSide),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${to.name} adlı kişiye devret', style: c.t.headlineSmall),
        const SizedBox(height: 6),
        Text('İş hemen ${to.name} adlı kişiye geçer, ona bildirim gider.', style: c.t.bodySmall),
        const SizedBox(height: 14),
        TextField(controller: note, maxLength: 500, maxLines: 3, decoration: const InputDecoration(labelText: 'Not (isteğe bağlı)', hintText: 'Örn. Hafta sonu şehir dışındayım')),
        const SizedBox(height: 10),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Devret')),
      ]),
    ),
  );
  if (send != true || !context.mounted) return;
  try {
    await repo.requestHandover(task.id, to.userId, note.text.trim(), shareGuide: shareGuide);
    refreshHousehold(ref, householdId);
    if (context.mounted) showSnack(context, 'İş ${to.name} adlı kişiye devredildi');
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}
