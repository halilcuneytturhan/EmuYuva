import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/glass_nav.dart';
import '../../core/turkish.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../ads/ads.dart';
import '../home/home_screen.dart' show HeaderBar;
import '../tasks/quick_add_sheet.dart';
import 'invite_sheet.dart';
import 'summary_screen.dart';

String roleLabel(MemberRole r) => switch (r) { MemberRole.owner => 'Sahip', MemberRole.admin => 'Yönetici', MemberRole.member => 'Üye' };

class FamilyScreen extends ConsumerWidget {
  const FamilyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hh = ref.watch(activeHouseholdProvider);
    return Scaffold(
      body: AsyncBody(
        value: hh,
        onRetry: () => ref.invalidate(householdsProvider),
        builder: (h) {
          if (h == null) return const StateView(icon: Icons.cottage_outlined, title: 'Henüz yuvan yok');
          final members = ref.watch(membersProvider(h.id));
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(membersProvider(h.id));
              ref.invalidate(doneInMonthProvider);
            },
            child: CustomScrollView(slivers: [
              const SliverToBoxAdapter(child: HeaderBar(title: 'Ailem')),
              SliverToBoxAdapter(
                child: SectionLabel(h.name, trailing: h.canManage
                    ? TextButton.icon(onPressed: () => showInviteSheet(context, ref, h.id, myRole: h.myRole), icon: const Icon(Icons.person_add_alt_1_rounded, size: 20), label: const Text('Davet et'))
                    : null),
              ),
              ...switch (members) {
                AsyncData(:final value) => [
                    SliverList.separated(
                      itemCount: value.length,
                      separatorBuilder: (_, _) => const Divider(indent: kSide, endIndent: kSide),
                      itemBuilder: (context, i) => _MemberTile(household: h, member: value[i], isMe: value[i].userId == ref.read(repoProvider).currentUserId),
                    ),
                    SliverToBoxAdapter(child: _PlanHint(householdId: h.id, count: value.length)),
                    SliverToBoxAdapter(child: SummaryCard(household: h)),
                  ],
                AsyncError(:final error) => [SliverFillRemaining(hasScrollBody: false, child: StateView.error(error, onRetry: () => ref.invalidate(membersProvider(h.id))))],
                _ => [const SliverFillRemaining(hasScrollBody: false, child: LoadingView())],
              },
              if (h.canManage) SliverToBoxAdapter(child: _InviteList(householdId: h.id)),
              if (members.hasValue) const SliverToBoxAdapter(child: AdBanner()),
              SliverToBoxAdapter(child: SizedBox(height: GlassNavBar.reservedHeight(context) + 16)),
            ]),
          );
        },
      ),
    );
  }
}

class _PlanHint extends ConsumerWidget {
  const _PlanHint({required this.householdId, required this.count});
  final String householdId;
  final int count;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(planProvider(householdId)).value;
    if (plan == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(kSide, 12, kSide, 0),
      child: Text('$count / ${plan.maxMembers} üye${plan.isFamily ? ' · EmuYuva Aile' : ' · Ücretsiz plan'}', style: context.t.bodySmall),
    );
  }
}

class _MemberTile extends ConsumerWidget {
  const _MemberTile({required this.household, required this.member, required this.isMe});
  final Household household;
  final Member member;
  final bool isMe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canAct = isMe || household.myRole == MemberRole.owner || (household.myRole == MemberRole.admin && member.role == MemberRole.member);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: kSide),
      leading: Avatar(member.name),
      title: Text(isMe ? '${member.name} (sen)' : member.name),
      subtitle: Text(roleLabel(member.role)),
      trailing: canAct || !isMe ? const Icon(Icons.more_horiz_rounded) : null,
      onTap: canAct || !isMe ? () => _actions(context, ref, canAct) : null,
    );
  }

  Future<void> _actions(BuildContext context, WidgetRef ref, bool canAct) async {
    final repo = ref.read(repoProvider);
    final owner = household.myRole == MemberRole.owner;
    final choice = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (!isMe)
            Padding(
              padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, 10),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                icon: const Icon(Icons.add_task_rounded),
                label: const Text('Görev ver'),
                onPressed: () => Navigator.pop(c, 'assign'),
              ),
            ),
          if (owner && !isMe && member.role == MemberRole.member) ListTile(leading: const Icon(Icons.admin_panel_settings_outlined), title: const Text('Yönetici yap'), onTap: () => Navigator.pop(c, 'admin')),
          if (owner && !isMe && member.role == MemberRole.admin) ListTile(leading: const Icon(Icons.person_outline), title: const Text('Üye yap'), onTap: () => Navigator.pop(c, 'member')),
          if (owner && !isMe) ListTile(leading: const Icon(Icons.workspace_premium_outlined), title: const Text('Sahipliği devret'), onTap: () => Navigator.pop(c, 'transfer')),
          if (!isMe && canAct) ListTile(leading: Icon(Icons.person_remove_outlined, color: c.c.danger), title: Text('Yuvadan çıkar', style: TextStyle(color: c.c.danger)), onTap: () => Navigator.pop(c, 'remove')),
          if (isMe && member.role != MemberRole.owner) ListTile(leading: Icon(Icons.logout_rounded, color: c.c.danger), title: Text('Yuvadan ayrıl', style: TextStyle(color: c.c.danger)), onTap: () => Navigator.pop(c, 'leave')),
          if (isMe && member.role == MemberRole.owner)
            const ListTile(leading: Icon(Icons.info_outline), title: Text('Sahip olarak ayrılmadan önce sahipliği başka bir üyeye devretmelisin.')),
        ]),
      ),
    );
    if (choice == null || !context.mounted) return;
    if (choice == 'assign') return showAddSheet(context, assigneeId: member.userId);
    try {
      switch (choice) {
        case 'admin' || 'member':
          await repo.setRole(household.id, member.userId, choice == 'admin' ? MemberRole.admin : MemberRole.member);
        case 'transfer':
          if (!await confirm(context, 'Sahipliği devret', '${member.name} yuvanın sahibi olacak. Sen yönetici olarak kalacaksın. Abonelik ve yuva silme yetkisi yeni sahibe geçer.', ok: 'Devret')) return;
          await repo.transferOwnership(household.id, member.userId);
          ref.invalidate(householdsProvider);
        case 'remove' || 'leave':
          final p = await repo.exitPreview(household.id, member.userId);
          if (!context.mounted) return;
          final who = choice == 'leave' ? 'Ayrıldığında' : '${member.name} çıkarıldığında';
          final ok = await confirm(
            context,
            choice == 'leave' ? 'Yuvadan ayrıl' : 'Yuvadan çıkar',
            '$who:\n'
                '• Yuvaya erişim sunucuda hemen kapanır.\n'
                '• ${p.openTasks} açık iş sorumlusuz kalır ve yeniden atanmak üzere gösterilir.\n'
                '• Yuvayla paylaşılmış ${p.sharedGuides} rehber yuvada kalır.\n'
                '• "Sadece ben" ve seçili kişilerle paylaşılmış ${p.privateGuides} rehber çöp kutusuna taşınır ve 30 gün sonra silinir.\n'
                '• Cihaza önceden indirilmiş bilgiler bir sonraki senkronizasyonda temizlenir; çevrimdışı bir cihazdaki kopya anında geri alınamaz.',
            ok: choice == 'leave' ? 'Ayrıl' : 'Çıkar',
            destructive: true,
          );
          if (!ok) return;
          await repo.removeMember(household.id, member.userId);
          if (choice == 'leave') {
            await ref.read(activeHouseholdIdProvider.notifier).select(null);
            ref.invalidate(householdsProvider);
          }
      }
      refreshHousehold(ref, household.id);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}

class _InviteList extends ConsumerWidget {
  const _InviteList({required this.householdId});
  final String householdId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(repoProvider);
    return FutureBuilder<List<Invite>>(
      future: repo.invites(householdId),
      builder: (context, snap) {
        final active = (snap.data ?? []).where((i) => i.active).toList();
        if (active.isEmpty) return const SizedBox.shrink();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SectionLabel('Açık davetler'),
          for (final i in active)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: kSide),
              leading: const Icon(Icons.vpn_key_outlined),
              title: Text('••••••••${i.hint} · ${roleLabel(i.role)}'),
              subtitle: Text('${i.useCount}/${i.maxUses} kullanıldı · ${trDate(i.expiresAt)} tarihine kadar'),
              trailing: TextButton(
                onPressed: () async {
                  try {
                    await repo.revokeInvite(i.id);
                    (context as Element).markNeedsBuild();
                  } catch (e) {
                    if (context.mounted) showError(context, e);
                  }
                },
                child: const Text('İptal et'),
              ),
            ),
        ]);
      },
    );
  }
}
