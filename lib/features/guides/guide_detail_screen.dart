import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/turkish.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/supabase_repository.dart';
import '../ads/ads.dart';
import 'templates.dart';

final _attachmentsProvider = FutureProvider.autoDispose.family<List<Attachment>, String>((ref, id) => ref.watch(repoProvider).attachments(id));
final _offlineProvider = FutureProvider.autoDispose.family<bool, String>((ref, id) async {
  final repo = ref.watch(repoProvider);
  return repo is SupabaseRepository ? repo.isOffline(id) : false;
});

class GuideDetailScreen extends ConsumerWidget {
  const GuideDetailScreen({super.key, required this.guideId, this.trialId});
  final String guideId;
  final String? trialId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final guide = ref.watch(guideProvider(guideId));
    return Scaffold(
      appBar: AppBar(actions: [
        if (guide.hasValue) ...[
          IconButton(tooltip: 'Düzenle', icon: const Icon(Icons.edit_outlined), onPressed: () => context.push('/guides/$guideId/edit')),
          _Menu(guide: guide.value!),
        ],
      ]),
      body: AsyncBody(
        value: guide,
        onRetry: () => ref.invalidate(guideProvider(guideId)),
        builder: (g) => _Body(guide: g, trialId: trialId),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.guide, this.trialId});
  final Guide guide;
  final String? trialId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = guide;
    final members = ref.watch(membersProvider(g.householdId)).value ?? const [];
    final attachments = ref.watch(_attachmentsProvider(g.id)).value ?? const [];
    final tasks = (ref.watch(tasksProvider(g.householdId)).value ?? const []).where((t) => t.series.guideId == g.id && !t.isClosed).toList();
    String name(String? id) => members.where((m) => m.userId == id).map((m) => m.name).firstOrNull ?? 'Eski üye';
    final visText = switch (g.visibility) {
      GuideVisibility.private => 'Sadece sen',
      GuideVisibility.household => 'Yuvadaki herkes',
      GuideVisibility.selected => 'Seçili üyeler: ${g.sharedWith.map(name).join(', ')}',
    };

    return ListView(padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, 48), children: [
      Text(trUpper(guideCategories[g.category] ?? 'Genel'), style: context.t.labelSmall),
      const SizedBox(height: 4),
      Text(g.title, style: context.t.headlineMedium),
      if (g.summary.isNotEmpty) ...[const SizedBox(height: 8), Text(g.summary, style: context.t.bodyLarge)],
      const SizedBox(height: 10),
      Text(
        '${name(g.createdBy)} oluşturdu · ${g.updatedAt != null ? 'son düzenleme ${name(g.updatedBy)}, ${trRelative(g.updatedAt!, DateTime.now())}' : ''}',
        style: context.t.bodySmall,
      ),
      Text(visText, style: context.t.bodySmall),
      if (g.verifiedAt != null) Text('Güncel olarak onaylandı · ${trDate(g.verifiedAt!)}', style: context.t.bodySmall?.copyWith(color: context.c.success)),
      if (g.locationHint.isNotEmpty) ...[
        const SizedBox(height: 16),
        Panel(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(Icons.place_outlined, color: context.c.label), const SizedBox(width: 12), Expanded(child: Text(g.locationHint))])),
      ],
      const SectionLabelPad('Adımlar'),
      if (g.steps.isEmpty) Text('Henüz adım eklenmemiş.', style: context.t.bodyMedium?.copyWith(color: context.c.muted)),
      for (var i = 0; i < g.steps.length; i++)
        _StepRow(index: i, text: g.steps[i]),
      if (g.contactName.isNotEmpty || g.contactPhone.isNotEmpty) ...[
        const SectionLabelPad('İlgili kişi'),
        Panel(
          padding: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Icons.contact_phone_outlined),
            title: Text(g.contactName.isEmpty ? g.contactPhone : g.contactName),
            subtitle: g.contactName.isNotEmpty && g.contactPhone.isNotEmpty ? Text(g.contactPhone) : null,
            trailing: g.contactPhone.isEmpty ? null : IconButton(tooltip: 'Ara', icon: const Icon(Icons.call_outlined), onPressed: () => launchUrl(Uri(scheme: 'tel', path: g.contactPhone))),
          ),
        ),
      ],
      if (attachments.isNotEmpty) ...[
        const SectionLabelPad('Ekler'),
        Wrap(spacing: 10, runSpacing: 10, children: [for (final a in attachments) _AttachmentChip(attachment: a)]),
      ],
      if (g.tags.isNotEmpty) ...[
        const SizedBox(height: 16),
        Wrap(spacing: 8, children: [for (final t in g.tags) Chip(label: Text('#$t'))]),
      ],
      if (tasks.isNotEmpty) ...[
        const SectionLabelPad('İlgili işler'),
        for (final t in tasks)
          ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.check_circle_outline_rounded), title: Text(t.series.title), subtitle: Text('${trDayLabel(t.dueOn, DateTime.now())} · ${name(t.assigneeId)}'), onTap: () => context.push('/tasks/${t.id}')),
      ],
      const SizedBox(height: 24),
      OutlinedButton.icon(
        icon: const Icon(Icons.verified_outlined),
        label: const Text('Bu bilgi güncel'),
        onPressed: () async {
          try {
            await ref.read(repoProvider).verifyGuide(g.id);
            ref.invalidate(guideProvider(g.id));
            if (context.mounted) showSnack(context, 'Teşekkürler, güncel olarak işaretlendi');
          } catch (e) {
            if (context.mounted) showError(context, e);
          }
        },
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(icon: const Icon(Icons.add_task_rounded), label: const Text('Bu rehberle iş oluştur'), onPressed: () => context.push('/task/new?guide=${g.id}')),
      // Banner 320 birim; kenar boşluğuyla sığmayan dar ekranda gösterilmez.
      if (MediaQuery.sizeOf(context).width >= 320 + 2 * kSide) const AdBanner(),
    ]);
  }
}

class SectionLabelPad extends StatelessWidget {
  const SectionLabelPad(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 10),
        child: Semantics(header: true, child: Text(trUpper(text), style: context.t.labelMedium)),
      );
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.index, required this.text});
  final int index;
  final String text;

  @override
  Widget build(BuildContext context) {
    final (:question, :answer) = splitStep(text);
    return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Semantics(
          label: 'Adım ${index + 1}: $text',
          excludeSemantics: true,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 30, height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: context.c.strong),
              child: Text('${index + 1}', style: const TextStyle(color: Brand.cream, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 12),
            Expanded(child: Padding(padding: const EdgeInsets.only(top: 4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (question != null) Text(question, style: context.t.titleMedium),
              if (question != null && answer.isNotEmpty) const SizedBox(height: 3),
              if (answer.isNotEmpty) Text(answer, style: context.t.bodyLarge),
            ]))),
          ]),
        ),
      );
  }
}

class _AttachmentChip extends ConsumerWidget {
  const _AttachmentChip({required this.attachment});
  final Attachment attachment;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ActionChip(
        avatar: Icon(attachment.isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined, size: 18),
        label: Text(attachment.path.split('/').last, overflow: TextOverflow.ellipsis),
        onPressed: () async {
          try {
            final url = await ref.read(repoProvider).signedUrl(attachment);
            await launchUrl(Uri.parse(url), mode: LaunchMode.inAppBrowserView);
          } catch (e) {
            if (context.mounted) showError(context, e);
          }
        },
      );
}


class _Menu extends ConsumerWidget {
  const _Menu({required this.guide});
  final Guide guide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(repoProvider);
    final offline = ref.watch(_offlineProvider(guide.id)).value ?? false;
    final isOwner = guide.createdBy == repo.currentUserId;
    return PopupMenuButton<String>(
      tooltip: 'Diğer işlemler',
      onSelected: (v) async {
        final h = guide.householdId;
        try {
          switch (v) {
            case 'pin':
              await repo.setGuideFlags(guide.id, pinned: !guide.pinned);
            case 'offline':
              if (repo is SupabaseRepository) await repo.setOffline(guide, !offline);
              ref.invalidate(_offlineProvider(guide.id));
              if (context.mounted) showSnack(context, offline ? 'Çevrimdışı kopya kaldırıldı' : 'Bu rehber çevrimdışı da okunabilecek');
              return;
            case 'history':
              if (context.mounted) context.push('/guides/${guide.id}/history');
              return;
            case 'archive':
              await repo.setGuideFlags(guide.id, archived: !guide.archived);
            case 'delete':
              await repo.setGuideFlags(guide.id, deleted: true);
              refreshHousehold(ref, h);
              if (context.mounted) {
                final messenger = ScaffoldMessenger.of(context);
                context.pop();
                messenger.showSnackBar(SnackBar(
                  content: const Text('Rehber çöp kutusuna taşındı (30 gün saklanır)'),
                  action: SnackBarAction(label: 'Geri al', onPressed: () async {
                    await repo.setGuideFlags(guide.id, deleted: false);
                    refreshHousehold(ref, h);
                  }),
                ));
              }
              return;
          }
          ref.invalidate(guideProvider(guide.id));
          refreshHousehold(ref, h);
        } catch (e) {
          if (context.mounted) showError(context, e);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: 'pin', child: Text(guide.pinned ? 'Sabitlemeyi kaldır' : 'Sabitle')),
        if (!repo.isDemo) PopupMenuItem(value: 'offline', child: Text(offline ? 'Çevrimdışı kopyayı kaldır' : 'Çevrimdışı kullan')),
        const PopupMenuItem(value: 'history', child: Text('Sürüm geçmişi')),
        if (isOwner || guide.visibility == GuideVisibility.household) PopupMenuItem(value: 'archive', child: Text(guide.archived ? 'Arşivden çıkar' : 'Arşivle')),
        if (isOwner || guide.visibility == GuideVisibility.household) const PopupMenuItem(value: 'delete', child: Text('Sil')),
      ],
    );
  }
}

final _versionsProvider = FutureProvider.autoDispose.family<List<GuideVersion>, String>((ref, id) => ref.watch(repoProvider).versions(id));

class GuideHistoryScreen extends ConsumerWidget {
  const GuideHistoryScreen({super.key, required this.guideId});
  final String guideId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final versions = ref.watch(_versionsProvider(guideId));
    final g = ref.watch(guideProvider(guideId)).value;
    final members = g == null ? const <Member>[] : ref.watch(membersProvider(g.householdId)).value ?? const [];
    return Scaffold(
      appBar: AppBar(title: const Text('Sürüm geçmişi')),
      body: AsyncBody(
        value: versions,
        builder: (list) => list.isEmpty
            ? const StateView(icon: Icons.history_rounded, title: 'Geçmiş yok')
            : ListView.builder(
                padding: const EdgeInsets.only(bottom: 32),
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final v = list[i];
                  final who = members.where((m) => m.userId == v.editedBy).map((m) => m.name).firstOrNull ?? 'Eski üye';
                  return ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(horizontal: kSide),
                    title: Text('Sürüm ${v.version} · ${v.title}'),
                    subtitle: Text('$who · ${trDate(v.createdAt)}'),
                    childrenPadding: const EdgeInsets.fromLTRB(kSide, 0, kSide, 12),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [for (var j = 0; j < v.steps.length; j++) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('${j + 1}. ${v.steps[j]}'))],
                  );
                },
              ),
      ),
    );
  }
}
