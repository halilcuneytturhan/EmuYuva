import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/task_order.dart';
import '../ads/ads.dart';
import 'task_widgets.dart';

enum TaskFilter { mine, all, today, upcoming, overdue }

/// Filtre mantığı ayrı tutulur; testlerle doğrulanır.
List<TaskItem> filterTasks(List<TaskItem> all, TaskFilter f, String? me, DateTime now) {
  final today = dateOnly(now);
  // Bugün bitenler gün sonuna kadar listede kalır.
  final open = all.where((t) => !t.isClosed || t.doneToday(now));
  return switch (f) {
    TaskFilter.mine => open.where((t) => t.assigneeId == me).toList(),
    TaskFilter.all => all.where((t) => t.status != TaskStatus.cancelled && (!t.isClosed || !t.dueOn.isBefore(today.subtract(const Duration(days: 7))))).toList(),
    TaskFilter.today => open.where((t) => t.isToday(now)).toList(),
    TaskFilter.upcoming => open.where((t) => t.dueOn.isAfter(today)).toList(),
    TaskFilter.overdue => open.where((t) => t.dueOn.isBefore(today)).toList(),
  };
}

class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});
  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  TaskFilter _filter = TaskFilter.all;

  static const _labels = {
    TaskFilter.mine: 'Bana ait',
    TaskFilter.all: 'Tümü',
    TaskFilter.today: 'Bugün',
    TaskFilter.upcoming: 'Yaklaşan',
    TaskFilter.overdue: 'Geciken',
  };

  @override
  Widget build(BuildContext context) {
    final hh = ref.watch(activeHouseholdProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Tüm işler')),
      body: AsyncBody(
        value: hh,
        builder: (h) {
          if (h == null) return const LoadingView();
          final tasks = ref.watch(tasksProvider(h.id));
          final me = ref.watch(repoProvider).currentUserId;
          return RefreshIndicator(
            onRefresh: () async => refreshHousehold(ref, h.id),
            child: CustomScrollView(slivers: [
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 56,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(kSide, 10, kSide, 0),
                    children: [
                      for (final f in const [TaskFilter.all, TaskFilter.mine, TaskFilter.overdue])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(label: Text(_labels[f]!), selected: _filter == f, onSelected: (_) => setState(() => _filter = f)),
                        ),
                    ],
                  ),
                ),
              ),
              ...switch (tasks) {
                AsyncData(:final value) => () {
                    final list = filterTasks(value, _filter, me, DateTime.now());
                    if (list.isEmpty) {
                      return [
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: StateView(
                            icon: Icons.task_alt_rounded,
                            title: _filter == TaskFilter.overdue ? 'Geciken iş yok' : 'Burada iş yok',
                          ),
                        ),
                      ];
                    }
                    final personal = _filter == TaskFilter.mine;
                    final mine = personal ? ref.watch(myTaskOrderProvider(h.id)).value ?? const <String>[] : null;
                    return [
                      const SliverToBoxAdapter(child: SizedBox(height: 14)),
                      TaskListSliver(key: ValueKey(_filter), tasks: sortTasks(list, mine: mine), householdId: h.id, personal: personal),
                    ];
                  }(),
                AsyncError(:final error) => [SliverFillRemaining(hasScrollBody: false, child: StateView.error(error, onRetry: () => ref.invalidate(tasksProvider(h.id))))],
                _ => [const SliverFillRemaining(hasScrollBody: false, child: LoadingView())],
              },
              if (tasks.value?.isNotEmpty ?? false) const SliverToBoxAdapter(child: AdBanner()),
              SliverToBoxAdapter(child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 24)),
            ]),
          );
        },
      ),
    );
  }
}
