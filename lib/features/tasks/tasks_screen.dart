import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/glass_nav.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../home/home_screen.dart' show HeaderBar;
import 'task_widgets.dart';

enum TaskFilter { mine, all, today, upcoming, overdue }

/// Filtre mantığı ayrı tutulur; testlerle doğrulanır.
List<TaskItem> filterTasks(List<TaskItem> all, TaskFilter f, String? me, DateTime now) {
  final today = dateOnly(now);
  final open = all.where((t) => !t.isClosed);
  return switch (f) {
    TaskFilter.mine => open.where((t) => t.assigneeId == me).toList(),
    TaskFilter.all => all.where((t) => t.status != TaskStatus.cancelled && (!t.isClosed || !t.dueOn.isBefore(today.subtract(const Duration(days: 7))))).toList(),
    TaskFilter.today => open.where((t) => t.isToday(now)).toList(),
    TaskFilter.upcoming => open.where((t) => t.dueOn.isAfter(today)).toList(),
    TaskFilter.overdue => open.where((t) => t.isOverdue(now)).toList(),
  };
}

class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});
  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  TaskFilter _filter = TaskFilter.mine;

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
      body: AsyncBody(
        value: hh,
        builder: (h) {
          if (h == null) return const LoadingView();
          final tasks = ref.watch(tasksProvider(h.id));
          final me = ref.watch(repoProvider).currentUserId;
          return RefreshIndicator(
            onRefresh: () async => refreshHousehold(ref, h.id),
            child: CustomScrollView(slivers: [
              const SliverToBoxAdapter(child: HeaderBar(title: 'İşler')),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 56,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(kSide, 10, kSide, 0),
                    children: [
                      for (final f in const [TaskFilter.mine, TaskFilter.all, TaskFilter.overdue])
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
                            body: 'Yeni bir iş eklemek için alttaki + düğmesine dokun.',
                          ),
                        ),
                      ];
                    }
                    return [SliverList.builder(itemCount: list.length, itemBuilder: (c, i) => TaskTile(task: list[i], householdId: h.id))];
                  }(),
                AsyncError(:final error) => [SliverFillRemaining(hasScrollBody: false, child: StateView.error(error, onRetry: () => ref.invalidate(tasksProvider(h.id))))],
                _ => [const SliverFillRemaining(hasScrollBody: false, child: LoadingView())],
              },
              SliverToBoxAdapter(child: SizedBox(height: GlassNavBar.reservedHeight(context) + 16)),
            ]),
          );
        },
      ),
    );
  }
}
