import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/glass_nav.dart';
import '../../core/turkish.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../tasks/task_widgets.dart';

/// Üst başlık: tarih etiketi, sayfa adı, aktif yuva seçici ve sağ üstte ayarlar.
class HeaderBar extends ConsumerWidget {
  const HeaderBar({super.key, required this.title, this.showDate = false});
  final String title;
  final bool showDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final households = ref.watch(householdsProvider).value ?? const [];
    final active = ref.watch(activeHouseholdProvider).value;
    final pending = ref.watch(pendingOpsProvider).value ?? const [];
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(kSide, 14, 12, 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (showDate) Text(trDate(DateTime.now(), weekday: true).toUpperCase(), style: context.t.labelSmall),
              if (households.length > 1 && active != null)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _switch(context, ref, households, active),
                  child: Semantics(
                    button: true,
                    label: 'Aktif yuva ${active.name}, değiştir',
                    excludeSemantics: true,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Flexible(child: Text(active.name.toUpperCase(), style: context.t.labelSmall, overflow: TextOverflow.ellipsis)),
                        Icon(Icons.expand_more_rounded, size: 18, color: context.c.label),
                      ]),
                    ),
                  ),
                )
              else if (active != null && !showDate)
                Text(active.name.toUpperCase(), style: context.t.labelSmall, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 4),
              Semantics(header: true, child: Text(title, style: context.t.headlineMedium)),
            ]),
          ),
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

  void _switch(BuildContext context, WidgetRef ref, List<Household> all, Household active) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SectionLabel('Yuvalarım'),
          for (final h in all)
            ListTile(
              leading: Icon(h.id == active.id ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: c.c.label),
              title: Text(h.name),
              onTap: () {
                ref.read(activeHouseholdIdProvider.notifier).select(h.id);
                Navigator.pop(c);
              },
            ),
          ListTile(leading: const Icon(Icons.add_home_outlined), title: const Text('Yeni yuva oluştur'), onTap: () {
            Navigator.pop(c);
            context.push('/create');
          }),
          ListTile(leading: const Icon(Icons.key_outlined), title: const Text('Davetle katıl'), onTap: () {
            Navigator.pop(c);
            context.push('/join');
          }),
        ]),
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
    final handovers = ref.watch(handoversProvider(h.id)).value ?? const [];
    final trials = ref.watch(trialsProvider(h.id)).value ?? const [];
    final members = ref.watch(membersProvider(h.id)).value ?? const [];
    final today = DateTime.now();
    String nameOf(String? id) => members.where((m) => m.userId == id).map((m) => m.name).firstOrNull ?? 'Biri';

    final incoming = handovers.where((x) => x.toUser == me).toList();

    return RefreshIndicator(
      onRefresh: () async => refreshHousehold(ref, h.id),
      child: CustomScrollView(slivers: [
        const SliverToBoxAdapter(child: HeaderBar(title: 'Yuvam', showDate: true)),

        // Devir istekleri
        for (final hv in incoming)
          SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(kSide, 14, kSide, 0), child: HandoverCard(handover: hv, fromName: nameOf(hv.fromUser), householdId: h.id))),

        // Prova davetleri
        for (final t in trials)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(kSide, 14, kSide, 0),
              child: BandCard(
                band: Band.plum,
                onTap: () => context.push('/guides/${t.guideId}?trial=${t.id}'),
                semanticLabel: 'Prova daveti: ${t.guideTitle}',
                child: Row(children: [
                  const Icon(Icons.fact_check_outlined, size: 28),
                  const SizedBox(width: 14),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${nameOf(t.requestedBy)} bir rehberi denemeni istiyor', style: const TextStyle(fontSize: 13)),
                    const SizedBox(height: 2),
                    Text(t.guideTitle, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                  ])),
                  const Icon(Icons.chevron_right_rounded),
                ]),
              ),
            ),
          ),

        ...switch (tasks) {
          AsyncData(:final value) => _taskSections(context, ref, value, me, today, h),
          AsyncError(:final error) => [SliverToBoxAdapter(child: SizedBox(height: 260, child: StateView.error(error, onRetry: () => ref.invalidate(tasksProvider(h.id)))))],
          _ => [const SliverToBoxAdapter(child: SizedBox(height: 160, child: LoadingView()))],
        },

        // Sabitlenmiş rehberler
        ...switch (guides) {
          AsyncData(:final value) when value.isEmpty => [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(kSide, 22, kSide, 0),
                  child: BandCard(
                    band: Band.burgundy,
                    onTap: () => context.push('/guide/new?template=pick'),
                    semanticLabel: 'İlk rehberini ekle',
                    child: const Row(children: [
                      Icon(Icons.auto_stories_rounded, size: 30),
                      SizedBox(width: 14),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('İlk rehberini ekle', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                        SizedBox(height: 4),
                        Text('Kombi, yedek anahtar, evcil hayvan… Bildiğin bir düzenle başla.'),
                      ])),
                    ]),
                  ),
                ),
              ),
            ],
          AsyncData(:final value) when value.any((g) => g.pinned) => [
              const SliverToBoxAdapter(child: SectionLabel('Sabitlenmiş rehberler')),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 132,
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
                            Text(categoryLabel(g.category).toUpperCase(), style: const TextStyle(fontFamily: mono, fontWeight: FontWeight.w700, fontSize: 11, letterSpacing: 1.2)),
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

        // Eksik bilgi provası girişi
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(kSide, 22, kSide, 0),
            child: Panel(
              onTap: () => context.push('/rehearsal'),
              child: Row(children: [
                Container(
                  width: 44, height: 44,
                  decoration: BoxDecoration(color: context.c.panel, borderRadius: BorderRadius.circular(14)),
                  child: Icon(Icons.fact_check_outlined, color: context.c.label),
                ),
                const SizedBox(width: 14),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Eksik bilgi provası', style: context.t.titleMedium),
                  const SizedBox(height: 2),
                  Text('Bir hafta işleri takip edemesen, diğerleri nerede zorlanır?', style: context.t.bodySmall),
                ])),
                Icon(Icons.chevron_right_rounded, color: context.c.muted),
              ]),
            ),
          ),
        ),

        SliverToBoxAdapter(child: SizedBox(height: GlassNavBar.reservedHeight(context) + 16)),
      ]),
    );
  }

  List<Widget> _taskSections(BuildContext context, WidgetRef ref, List<TaskItem> all, String? me, DateTime today, Household h) {
    final open = all.where((t) => !t.isClosed).toList();
    // Tek liste: bugün ve geciken, bana ait olanlar. Sahipsiz işler ayrıca.
    final today_ = open.where((t) => t.assigneeId == me && (t.isToday(today) || t.isOverdue(today))).toList()
      ..sort((a, b) => a.dueOn.compareTo(b.dueOn));
    final unassigned = open.where((t) => t.assigneeId == null && !t.dueOn.isAfter(today.add(const Duration(days: 7)))).toList();

    Widget section(String label, List<TaskItem> items) => SliverMainAxisGroup(slivers: [
          SliverToBoxAdapter(child: SectionLabel(label)),
          SliverList.builder(itemCount: items.length, itemBuilder: (context, i) => TaskTile(task: items[i], householdId: h.id)),
        ]);

    return [
      if (today_.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(kSide, 18, kSide, 0),
            child: Text(open.isEmpty ? 'Henüz iş yok. Eklemek için + düğmesine dokun.' : 'Bugün sana ait iş yok.', style: context.t.bodyMedium?.copyWith(color: context.c.muted)),
          ),
        )
      else
        section('Bugün', today_),
      if (unassigned.isNotEmpty) section('Kimse üstlenmedi', unassigned),
    ];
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
