import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/glass_nav.dart';
import '../../core/turkish.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/task_order.dart';
import '../ads/ads.dart';
import '../auth/account.dart';
import '../family/invite_sheet.dart';
import '../tasks/quick_add_sheet.dart';
import '../tasks/task_widgets.dart';

/// Üst başlık: tarih etiketi, sayfa adı ve sağ üstte ayarlar.
class HeaderBar extends ConsumerWidget {
  const HeaderBar({super.key, required this.title, this.showDate = false});
  final String title;
  final bool showDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(activeHouseholdProvider).value;
    final pending = ref.watch(pendingOpsProvider).value ?? const [];
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(kSide, 14, 12, 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (showDate) Text(trUpper(trDate(DateTime.now(), weekday: true)), style: context.t.labelSmall),
              if (active != null && !showDate)
                Text(trUpper(active.name), style: context.t.labelSmall, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 4),
              Semantics(header: true, child: Text(title, style: context.t.headlineMedium)),
            ]),
          ),
          if (ref.watch(planPromoProvider)) const _PlanButton(),
          RoundIconButton(
            icon: Icons.settings_outlined,
            label: pending.isNotEmpty ? 'Profil ve ayarlar, bekleyen işlem var' : 'Profil ve ayarlar',
            badge: pending.isNotEmpty,
            onPressed: () => context.push('/settings'),
          ),
        ]),
      ),
    );
  }

}

/// Aile planına giden altın düğme. Büyük yazıda yalnız simge kalır, başlık sıkışmaz.
class _PlanButton extends StatelessWidget {
  const _PlanButton();

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.textScalerOf(context).scale(10) > 13 || MediaQuery.sizeOf(context).width < 350;
    return Semantics(
      button: true,
      label: 'Aile Planı',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 3, right: 4),
        child: Material(
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => context.push('/settings/subscription'),
            child: Ink(
              height: 42,
              padding: EdgeInsets.symmetric(horizontal: compact ? 11 : 14),
              decoration: const BoxDecoration(gradient: planGradient),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.workspace_premium_rounded, size: 20, color: Brand.burgundyDeep),
                if (!compact) ...[
                  const SizedBox(width: 6),
                  const Text('Aile Planı', style: TextStyle(color: Brand.burgundyDeep, fontWeight: FontWeight.w800, fontSize: 14.5)),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hh = ref.watch(activeHouseholdProvider);
    return Scaffold(
      body: AsyncBody(
        value: hh,
        onRetry: () => ref.invalidate(householdsProvider),
        builder: (h) => h == null ? const LoadingView() : _HomeBody(household: h),
      ),
    );
  }
}

class _HomeBody extends ConsumerWidget {
  const _HomeBody({required this.household});
  final Household household;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final h = household;
    final me = ref.watch(repoProvider).currentUserId;
    final tasks = ref.watch(tasksProvider(h.id));
    final guides = ref.watch(guidesProvider(h.id));
    final today = DateTime.now();
    final pinned = (guides.value ?? const <Guide>[]).any((g) => g.pinned);
    final empty = tasks.hasValue && tasks.requireValue.every((t) => t.status == TaskStatus.cancelled);

    return RefreshIndicator(
      onRefresh: () async => refreshHousehold(ref, h.id),
      child: CustomScrollView(slivers: [
        const SliverToBoxAdapter(child: HeaderBar(title: 'Yuvam', showDate: true)),

        ...switch (tasks) {
          AsyncData(:final value) => _taskSections(context, ref, value, me, today, h),
          AsyncError(:final error) => [SliverToBoxAdapter(child: SizedBox(height: 260, child: StateView.error(error, onRetry: () => ref.invalidate(tasksProvider(h.id)))))],
          _ => [const SliverToBoxAdapter(child: SizedBox(height: 160, child: LoadingView()))],
        },

        if (empty)
          // Hiç iş yok: tek öneri ekranın ortasında, büyük durur.
          pinned ? const SliverToBoxAdapter(child: _FirstTask()) : const SliverFillRemaining(hasScrollBody: false, child: Center(child: _FirstTask()))
        else if (tasks.hasValue)
          SliverToBoxAdapter(child: _NextStep(household: h, taskCount: tasks.requireValue.length)),

        // Sabitlenmiş rehberler
        ...switch (guides) {
          AsyncData(:final value) when value.any((g) => g.pinned) => [
              const SliverToBoxAdapter(child: SectionLabel('Sabitlenmiş rehberler')),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 36 + MediaQuery.textScalerOf(context).scale(96), // büyük yazıda taşmaz
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: kSide),
                    itemCount: value.where((g) => g.pinned).length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, i) {
                      final g = value.where((g) => g.pinned).elementAt(i);
                      return SizedBox(
                        width: 220,
                        child: BandCard(
                          band: i.isEven ? Band.gold : Band.olive,
                          onTap: () => context.push('/guides/${g.id}'),
                          semanticLabel: 'Rehber: ${g.title}',
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(trUpper(categoryLabel(g.category)), style: const TextStyle(fontFamily: mono, fontWeight: FontWeight.w700, fontSize: 11, letterSpacing: 1.2)),
                            const Spacer(),
                            Text(g.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5, height: 1.2)),
                            Text('${g.steps.length} adım', style: const TextStyle(fontSize: 12.5)),
                          ]),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          _ => const <Widget>[],
        },

        if (tasks.value?.isNotEmpty ?? false) const SliverToBoxAdapter(child: AdBanner()),
        if (!empty || pinned) SliverToBoxAdapter(child: SizedBox(height: GlassNavBar.reservedHeight(context) + 16)),
      ]),
    );
  }

  List<Widget> _taskSections(BuildContext context, WidgetRef ref, List<TaskItem> all, String? me, DateTime today, Household h) {
    // Bugün bitenler tikiyle birlikte gün sonuna kadar yerinde kalır.
    final shown = all.where((t) => !t.isClosed || t.doneToday(today)).toList();
    // Tek liste: bugün ve geciken, bana ait olanlar. Sahipsiz işler ayrıca.
    final mine = sortTasks(
      shown.where((t) => t.assigneeId == me && (t.isClosed || t.isToday(today) || t.isOverdue(today))),
      mine: ref.watch(myTaskOrderProvider(h.id)).value ?? const [],
    );
    final weekEnd = dateOnly(today).add(const Duration(days: 7));
    final unassigned = sortTasks(shown.where((t) => t.assigneeId == null && !t.dueOn.isAfter(weekEnd)));
    // Ana ekran tek başına yetsin: önümüzdeki hafta kimin ne işi var (en çok 5 açık iş).
    var count = 0;
    final next = sortTasks(shown.where((t) => t.assigneeId != null && !mine.contains(t) && !t.dueOn.isAfter(weekEnd)))
        .where((t) => t.isClosed || count++ < 5)
        .toList();
    final doneCount = mine.where((t) => t.isClosed).length;

    List<Widget> section(String label, List<TaskItem> items, {bool personal = false, Widget? trailing}) => [
          SliverToBoxAdapter(child: SectionLabel(label, trailing: trailing)),
          TaskListSliver(key: ValueKey(label), tasks: items, householdId: h.id, personal: personal),
        ];
    if (all.every((t) => t.status == TaskStatus.cancelled)) return const [];

    return [
      if (mine.isNotEmpty)
        ...section('Bugün', mine, personal: true, trailing: Text('$doneCount / ${mine.length} tamam', style: context.t.bodySmall))
      else
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(kSide, 18, kSide, 0),
            child: Text('Bugün sana ait iş yok.', style: context.t.bodyMedium?.copyWith(color: context.c.muted)),
          ),
        ),
      if (unassigned.isNotEmpty) ...section('Kimse üstlenmedi', unassigned),
      if (next.isNotEmpty) ...section('Sıradakiler', next),
      SliverToBoxAdapter(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: TextButton(
              onPressed: () => context.push('/tasks'),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: Text('Tüm işleri gör')), Icon(Icons.chevron_right_rounded, size: 22)]),
            ),
          ),
        ),
      ),
    ];
  }
}

/// Yuvada hiç iş yokken ekranın ortasındaki kart.
class _FirstTask extends StatelessWidget {
  const _FirstTask();

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(24, 16, 24, GlassNavBar.reservedHeight(context) + 24),
        child: Container(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 26),
          decoration: BoxDecoration(
            color: context.c.surface,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: context.c.line),
            boxShadow: [BoxShadow(color: Brand.burgundy.withValues(alpha: 0.07), blurRadius: 30, offset: const Offset(0, 12))],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(
              child: Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(shape: BoxShape.circle, color: Brand.gold.withValues(alpha: 0.2)),
                child: Icon(Icons.add_task_rounded, size: 46, color: context.c.label),
              ),
            ),
            const SizedBox(height: 20),
            Text('İlk işini ekle', textAlign: TextAlign.center, style: context.t.headlineSmall),
            const SizedBox(height: 8),
            Text('Dokun, işini seç, bitti.', textAlign: TextAlign.center, style: context.t.bodyLarge?.copyWith(color: context.c.muted)),
            const SizedBox(height: 24),
            FilledButton.icon(onPressed: () => showAddSheet(context), icon: const Icon(Icons.add_rounded), label: const Text('İş ekle')),
          ]),
        ),
      );
}

/// Aynı anda tek öneri: aileyi davet, hesapsızsa yuvayı kaydet
/// (kaybedecek bir şeyi olunca kaydetme öne geçer).
class _NextStep extends ConsumerWidget {
  const _NextStep({required this.household, required this.taskCount});
  final Household household;
  final int taskCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(membersProvider(household.id)).value;
    final alone = household.canManage && members != null && members.length == 1;
    final unsaved = ref.watch(unsavedAccountProvider);
    final (IconData, String, String, VoidCallback) next;
    if (unsaved && (!alone || taskCount >= 3)) {
      next = (Icons.verified_user_outlined, 'Yuvanı kaydet', 'Telefonun değişirse kaybolmasın.', () => context.push('/settings/save-account'));
    } else if (alone) {
      next = (Icons.person_add_alt_1_rounded, 'Aileni davet et', 'İşleri birlikte paylaşın.', () => showInviteSheet(context, ref, household.id, myRole: household.myRole));
    } else {
      return const SizedBox.shrink();
    }
    final (icon, title, body, onTap) = next;
    return Padding(
      padding: const EdgeInsets.fromLTRB(kSide, 22, kSide, 0),
      child: BandCard(
        band: context.c.band,
        onTap: onTap,
        semanticLabel: title,
        child: Row(children: [
          Icon(icon, size: 30),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
              const SizedBox(height: 4),
              Text(body),
            ]),
          ),
        ]),
      ),
    );
  }
}

String categoryLabel(String c) => switch (c) {
      'konum' => 'Nerede?',
      'cihaz' => 'Cihaz',
      'alisveris' => 'Alışveriş',
      'evcil' => 'Evcil hayvan',
      'rutin' => 'Rutin iş',
      'destek' => 'Günlük destek',
      'iletisim' => 'İletişim',
      _ => 'Genel',
    };
