import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/turkish.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/recurrence.dart';
import 'task_widgets.dart';

final _taskProvider = FutureProvider.autoDispose.family<TaskItem, String>((ref, id) => ref.watch(repoProvider).task(id));

class TaskDetailScreen extends ConsumerWidget {
  const TaskDetailScreen({super.key, required this.occurrenceId});
  final String occurrenceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final task = ref.watch(_taskProvider(occurrenceId));
    final h = ref.watch(activeHouseholdProvider).value;
    return Scaffold(
      appBar: AppBar(actions: [
        if (task.hasValue && h != null)
          IconButton(tooltip: 'Düzenle', icon: const Icon(Icons.edit_outlined), onPressed: () => context.push('/tasks/$occurrenceId/edit')),
      ]),
      body: AsyncBody(
        value: task,
        onRetry: () => ref.invalidate(_taskProvider(occurrenceId)),
        builder: (t) {
          if (h == null) return const LoadingView();
          final members = ref.watch(membersProvider(h.id)).value ?? const [];
          final handovers = ref.watch(handoversProvider(h.id)).value ?? const [];
          String name(String? id) => members.where((m) => m.userId == id).map((m) => m.name).firstOrNull ?? 'Atanmamış';
          final pending = handovers.where((x) => x.occurrenceId == t.id).firstOrNull;
          final guide = t.series.guideId == null ? null : ref.watch(guideProvider(t.series.guideId!));
          final statusText = switch (t.status) { TaskStatus.open => 'Açık', TaskStatus.inProgress => 'Devam ediyor', TaskStatus.done => 'Tamamlandı', TaskStatus.cancelled => 'İptal edildi' };
          void refresh() {
            ref.invalidate(_taskProvider(occurrenceId));
            refreshHousehold(ref, h.id);
          }

          return ListView(padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, 40), children: [
            Text(statusText.toUpperCase(), style: context.t.labelSmall),
            const SizedBox(height: 4),
            Text(t.series.title, style: context.t.headlineMedium),
            if (t.series.description.isNotEmpty) ...[const SizedBox(height: 10), Text(t.series.description, style: context.t.bodyLarge)],
            const SizedBox(height: 18),
            Panel(
              padding: EdgeInsets.zero,
              child: Column(children: [
                _row(context, Icons.event_outlined, 'Tarih', '${trDate(t.dueOn, weekday: true)}${t.series.dueTime != null ? ', ${t.series.dueTime}' : ''}'),
                _row(context, Icons.repeat_rounded, 'Tekrar', recurrenceLabel(t.series)),
                _row(context, Icons.person_outline_rounded, 'Sorumlu', name(t.assigneeId)),
                if (t.series.backupId != null) _row(context, Icons.support_outlined, 'Yedek kişi', name(t.series.backupId)),
                _row(context, Icons.flag_outlined, 'Öncelik', ['Düşük', 'Normal', 'Yüksek'][t.series.priority]),
                if (t.series.remindMinutesBefore != null) _row(context, Icons.notifications_none_rounded, 'Hatırlatma', t.series.remindMinutesBefore == 0 ? 'Zamanında' : '${t.series.remindMinutesBefore} dk önce'),
              ]),
            ),
            if (guide != null) ...[
              const SizedBox(height: 14),
              switch (guide) {
                AsyncData(:final value) => BandCard(
                    band: Band.burgundy,
                    onTap: () => context.push('/guides/${value.id}'),
                    semanticLabel: 'Bağlı rehber: ${value.title}',
                    child: Row(children: [
                      const Icon(Icons.menu_book_rounded),
                      const SizedBox(width: 12),
                      Expanded(child: Text(value.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                      const Icon(Icons.chevron_right_rounded),
                    ]),
                  ),
                // Erişim yoksa rehberin adı bile gösterilmez.
                AsyncError() => Panel(child: Row(children: [Icon(Icons.lock_outline_rounded, color: context.c.muted), const SizedBox(width: 12), const Expanded(child: Text('Bu işe bağlı bir rehber var ama seninle paylaşılmamış.'))])),
                _ => const SizedBox(height: 56, child: LoadingView()),
              },
            ],
            if (pending != null) ...[
              const SizedBox(height: 14),
              Panel(
                child: Row(children: [
                  Icon(Icons.hourglass_top_rounded, color: context.c.label),
                  const SizedBox(width: 12),
                  Expanded(child: Text('${name(pending.toUser)} adlı kişinin yanıtı bekleniyor. Kabul edilene kadar sorumlu değişmez.')),
                  if (pending.fromUser == ref.read(repoProvider).currentUserId || h.canManage)
                    TextButton(
                      onPressed: () async {
                        await ref.read(repoProvider).cancelHandover(pending.id);
                        refresh();
                      },
                      child: const Text('Geri al'),
                    ),
                ]),
              ),
            ],
            const SizedBox(height: 24),
            if (!t.isClosed) ...[
              BusyButton(
                label: 'Tamamlandı',
                icon: Icons.check_rounded,
                onPressed: () async {
                  await completeTask(context, ref, t, h.id);
                  refresh();
                  if (context.mounted && context.canPop()) context.pop();
                },
              ),
              const SizedBox(height: 10),
              if (pending == null)
                OutlinedButton.icon(
                  icon: const Icon(Icons.swap_horiz_rounded),
                  label: const Text('Devret'),
                  onPressed: () async {
                    await startHandover(context, ref, t, h.id);
                    refresh();
                  },
                ),
              const SizedBox(height: 4),
              Row(children: [
                if (t.status == TaskStatus.open)
                  Expanded(child: TextButton(onPressed: () => _status(context, ref, t, TaskStatus.inProgress, refresh), child: const Text('Başladım'))),
                Expanded(child: TextButton(onPressed: () => _status(context, ref, t, TaskStatus.cancelled, refresh), child: const Text('İptal et'))),
              ]),
            ] else
              OutlinedButton(onPressed: () => _status(context, ref, t, TaskStatus.open, refresh), child: const Text('Yeniden aç')),
          ]);
        },
      ),
    );
  }

  Widget _row(BuildContext context, IconData icon, String label, String value) => ListTile(
        leading: Icon(icon),
        title: Text(label, style: context.t.bodySmall),
        subtitle: Text(value, style: context.t.bodyLarge),
      );

  Future<void> _status(BuildContext context, WidgetRef ref, TaskItem t, TaskStatus s, VoidCallback refresh) async {
    try {
      await ref.read(repoProvider).setTaskStatus(t.id, s);
      refresh();
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}
