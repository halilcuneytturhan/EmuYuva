import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/turkish.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';

typedef MemberSummary = ({String? userId, int total, List<(String, int)> titles});

/// Ayın işlerini kişilere ayırır: çok yapandan aza, her kişide en sık işler önce.
List<MemberSummary> summarize(List<DoneTask> done) {
  final byUser = <String?, Map<String, int>>{};
  for (final d in done) {
    final m = byUser.putIfAbsent(d.userId, () => {});
    m[d.title] = (m[d.title] ?? 0) + 1;
  }
  int byCount((String, int) a, (String, int) b) => b.$2 != a.$2 ? b.$2.compareTo(a.$2) : a.$1.compareTo(b.$1);
  return [
    for (final e in byUser.entries)
      (userId: e.key, total: e.value.values.fold(0, (a, b) => a + b), titles: [for (final t in e.value.entries) (t.key, t.value)]..sort(byCount)),
  ]..sort((a, b) => b.total.compareTo(a.total));
}

DateTime _thisMonth() => DateTime(DateTime.now().year, DateTime.now().month);

/// Ailem sekmesindeki giriş. Ücretsiz planda aile planına götürür.
class SummaryCard extends ConsumerWidget {
  const SummaryCard({super.key, required this.household});
  final Household household;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = familyFeatures(household, ref.watch(appModeProvider));
    if (!open && !ref.watch(planPromoProvider)) return const SizedBox.shrink();
    final done = open ? ref.watch(doneInMonthProvider((household.id, _thisMonth()))).value?.length : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(kSide, 20, kSide, 0),
      child: Panel(
        padding: const EdgeInsets.all(16),
        onTap: () => context.push(open ? '/summary' : '/settings/subscription'),
        child: Row(children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(color: Brand.gold, borderRadius: BorderRadius.circular(15)),
            child: const Icon(Icons.insights_rounded, size: 26, color: Brand.burgundyDeep),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Bu ay kim ne yaptı?', style: context.t.titleMedium),
              const SizedBox(height: 4),
              Text(!open ? 'Aylık özet Aile planında' : done == null ? 'Aylık özet' : done == 0 ? 'Henüz tamamlanan iş yok' : '$done iş tamamlandı', style: context.t.bodySmall),
            ]),
          ),
          Icon(open ? Icons.chevron_right_rounded : Icons.lock_outline_rounded, color: context.c.muted),
        ]),
      ),
    );
  }
}

/// Aylık özet: ayda kaç iş bitti, kim hangi işi kaç kez yaptı.
class SummaryScreen extends ConsumerStatefulWidget {
  const SummaryScreen({super.key});
  @override
  ConsumerState<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends ConsumerState<SummaryScreen> {
  DateTime _month = _thisMonth();

  void _move(int by) => setState(() => _month = DateTime(_month.year, _month.month + by));

  @override
  Widget build(BuildContext context) {
    final h = ref.watch(activeHouseholdProvider).value;
    if (h == null) return const Scaffold(body: LoadingView());
    if (!familyFeatures(h, ref.watch(appModeProvider))) {
      return Scaffold(
        appBar: AppBar(title: const Text('Aylık özet')),
        body: StateView(icon: Icons.insights_rounded, title: 'Aylık özet Aile planında', body: 'Ay boyunca kimin ne yaptığını tek ekranda gör.', action: () => context.push('/settings/subscription'), actionLabel: 'Planı incele'),
      );
    }
    final now = _thisMonth();
    final key = (h.id, _month);
    final done = ref.watch(doneInMonthProvider(key));
    final before = ref.watch(doneInMonthProvider((h.id, DateTime(_month.year, _month.month - 1)))).value;
    final members = ref.watch(membersProvider(h.id)).value ?? const <Member>[];
    return Scaffold(
      appBar: AppBar(title: const Text('Aylık özet')),
      body: ListView(padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, 40), children: [
        Row(children: [
          IconButton(tooltip: 'Önceki ay', onPressed: _month.isAfter(DateTime(now.year, now.month - 12)) ? () => _move(-1) : null, icon: const Icon(Icons.chevron_left_rounded)),
          Expanded(child: Text(trMonth(_month), textAlign: TextAlign.center, style: context.t.titleLarge)),
          IconButton(tooltip: 'Sonraki ay', onPressed: _month.isBefore(now) ? () => _move(1) : null, icon: const Icon(Icons.chevron_right_rounded)),
        ]),
        const SizedBox(height: 12),
        ...switch (done) {
          AsyncData(:final value) when value.isEmpty => [
              const Padding(padding: EdgeInsets.only(top: 60), child: StateView(icon: Icons.event_available_outlined, title: 'Bu ay tamamlanan iş yok', body: 'İşler tamamlandıkça burada görünür.')),
            ],
          AsyncData(:final value) => [
              BandCard(
                band: context.c.band,
                child: Column(children: [
                  Text('${value.length}', style: const TextStyle(fontFamily: 'InterTight', fontWeight: FontWeight.w900, fontSize: 52, height: 1.1)),
                  const Text('iş tamamlandı', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  if (before != null && before.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      switch (value.length - before.length) {
                        0 => 'Geçen ayla aynı',
                        final d when d > 0 => 'Önceki aydan $d fazla',
                        final d => 'Önceki aydan ${-d} az',
                      },
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  ],
                ]),
              ),
              const SizedBox(height: 24),
              for (final s in summarize(value)) _MemberCard(summary: s, all: value.length, name: members.where((m) => m.userId == s.userId).map((m) => m.name).firstOrNull ?? 'Eski üye'),
            ],
          AsyncError(:final error) => [Padding(padding: const EdgeInsets.only(top: 60), child: StateView.error(error, onRetry: () => ref.invalidate(doneInMonthProvider(key))))],
          _ => [const Padding(padding: EdgeInsets.only(top: 80), child: LoadingView())],
        },
      ]),
    );
  }
}

class _MemberCard extends StatelessWidget {
  const _MemberCard({required this.summary, required this.all, required this.name});
  final MemberSummary summary;
  final int all;
  final String name;

  @override
  Widget build(BuildContext context) {
    final rest = summary.titles.skip(5).fold(0, (a, t) => a + t.$2);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Avatar(name, size: 40),
            const SizedBox(width: 12),
            Expanded(child: Text(name, style: context.t.titleMedium)),
            const SizedBox(width: 8),
            Text('${summary.total} iş', style: context.t.titleMedium?.copyWith(color: context.c.label)),
          ]),
          const SizedBox(height: 12),
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(value: summary.total / all, minHeight: 8, color: Brand.gold, backgroundColor: context.c.panel),
            ),
          ),
          const SizedBox(height: 10),
          for (final (title, n) in summary.titles.take(5))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(children: [
                Expanded(child: Text(title, style: context.t.bodyMedium)),
                const SizedBox(width: 8),
                Text('$n kez', style: context.t.bodySmall),
              ]),
            ),
          if (rest > 0) Padding(padding: const EdgeInsets.only(top: 6), child: Text('ve $rest iş daha', style: context.t.bodySmall)),
        ]),
      ),
    );
  }
}
