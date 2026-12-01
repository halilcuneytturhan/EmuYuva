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

class TaskTile extends ConsumerWidget {
  const TaskTile({super.key, required this.task, required this.householdId});
  final TaskItem task;
  final String householdId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(membersProvider(householdId)).value ?? const [];
    final who = members.where((m) => m.userId == task.assigneeId).map((m) => m.name).firstOrNull;
    final today = DateTime.now();
    final overdue = task.isOverdue(today);
    final done = task.status == TaskStatus.done;
    final sub = [
      trDayLabel(task.dueOn, today) + (task.series.dueTime != null ? ' ${task.series.dueTime}' : ''),
      who ?? 'Sorumlu yok',
      if (task.series.recurrence != Recurrence.once) recurrenceLabel(task.series),
      if (task.pendingSync) 'Gönderilmeyi bekliyor',
    ].join(' · ');
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 8, right: kSide),
      leading: Semantics(
        label: done ? 'Tamamlandı' : 'Tamamlandı olarak işaretle',
        checked: done,
        child: IconButton(
          iconSize: 28,
          icon: Icon(done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: done ? context.c.success : (overdue ? context.c.danger : context.c.muted)),
          onPressed: done || task.status == TaskStatus.cancelled ? null : () => completeTask(context, ref, task, householdId),
        ),
      ),
      title: Text(task.series.title, style: context.t.titleSmall?.copyWith(decoration: done ? TextDecoration.lineThrough : null)),
      subtitle: Text(sub, style: context.t.bodySmall?.copyWith(color: overdue ? context.c.danger : null)),
      trailing: task.series.priority == 2 ? Semantics(label: 'Yüksek öncelik', child: const Icon(Icons.priority_high_rounded, color: Brand.goldDeep)) : null,
      onTap: () => context.push('/tasks/${task.id}'),
    );
  }
}

Future<void> completeTask(BuildContext context, WidgetRef ref, TaskItem task, String householdId) async {
  HapticFeedback.lightImpact();
  try {
    await ref.read(repoProvider).completeTask(task.id);
    ref.invalidate(tasksProvider(householdId));
    ref.invalidate(activityProvider(householdId));
    if (context.mounted) {
      final next = nextDue(task.series, task.dueOn);
      showSnack(context, next == null ? 'İş tamamlandı' : 'Tamamlandı · Sonraki: ${trDate(next)}');
    }
  } catch (e) {
    ref.invalidate(tasksProvider(householdId));
    if (context.mounted) showError(context, e);
  }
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
          content: Text('Bu işe bağlı rehber şu an ${to.name} ile paylaşılmıyor. Devir kabul edilirse rehberi ${to.name} ile de paylaşmak ister misin?'),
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
        Text('${to.name} kabul edene kadar sorumluluk sende kalır.', style: c.t.bodySmall),
        const SizedBox(height: 14),
        TextField(controller: note, maxLength: 500, maxLines: 3, decoration: const InputDecoration(labelText: 'Not (isteğe bağlı)', hintText: 'Örn. Hafta sonu şehir dışındayım')),
        const SizedBox(height: 10),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Devir isteği gönder')),
      ]),
    ),
  );
  if (send != true || !context.mounted) return;
  try {
    await repo.requestHandover(task.id, to.userId, note.text.trim(), shareGuide: shareGuide);
    refreshHousehold(ref, householdId);
    if (context.mounted) showSnack(context, 'Devir isteği gönderildi');
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}
