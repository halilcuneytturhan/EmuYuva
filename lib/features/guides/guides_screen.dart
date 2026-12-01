import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/glass_nav.dart';
import '../../core/turkish.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../home/home_screen.dart' show HeaderBar;
import 'templates.dart';

/// Türkçe katlamalı arama + kategori/etiket filtresi. Yalnız erişilebilir
/// rehberler zaten sunucudan gelir (RLS).
List<Guide> searchGuides(List<Guide> all, String query, String? category, String? tag) => all.where((g) {
      if (category != null && g.category != category) return false;
      if (tag != null && !g.tags.any((t) => trFold(t) == trFold(tag))) return false;
      if (query.trim().isEmpty) return true;
      return trContains('${g.title} ${g.summary} ${g.tags.join(' ')} ${g.steps.join(' ')} ${g.locationHint}', query);
    }).toList();

class GuidesScreen extends ConsumerStatefulWidget {
  const GuidesScreen({super.key});
  @override
  ConsumerState<GuidesScreen> createState() => _GuidesScreenState();
}

class _GuidesScreenState extends ConsumerState<GuidesScreen> {
  final _search = TextEditingController();
  String? _category, _tag;
  bool _archived = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hh = ref.watch(activeHouseholdProvider);
    return Scaffold(
      body: AsyncBody(
        value: hh,
        builder: (h) {
          if (h == null) return const LoadingView();
          final guides = ref.watch(_archived ? archivedGuidesProvider(h.id) : guidesProvider(h.id));
          final members = ref.watch(membersProvider(h.id)).value ?? const [];
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(guidesProvider(h.id));
              ref.invalidate(archivedGuidesProvider(h.id));
            },
            child: CustomScrollView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, slivers: [
              const SliverToBoxAdapter(child: HeaderBar(title: 'Rehberler')),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(kSide, 12, kSide, 4),
                  child: TextField(
                    controller: _search,
                    textInputAction: TextInputAction.search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Rehberlerde ara',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(tooltip: 'Aramayı temizle', icon: const Icon(Icons.close_rounded), onPressed: () => setState(_search.clear)),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 52,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(kSide, 8, kSide, 0),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(label: const Text('Tümü'), selected: _category == null && !_archived, onSelected: (_) => setState(() {
                              _category = null;
                              _archived = false;
                            })),
                      ),
                      for (final e in guideCategories.entries)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(label: Text(e.value), selected: _category == e.key, onSelected: (s) => setState(() => _category = s ? e.key : null)),
                        ),
                      ChoiceChip(label: const Text('Arşiv'), selected: _archived, onSelected: (s) => setState(() => _archived = s)),
                    ],
                  ),
                ),
              ),
              if (_tag != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(kSide, 8, kSide, 0),
                    child: Align(alignment: Alignment.centerLeft, child: InputChip(label: Text('#$_tag'), onDeleted: () => setState(() => _tag = null))),
                  ),
                ),
              ...switch (guides) {
                AsyncData(:final value) => () {
                    final list = searchGuides(value, _search.text, _category, _tag);
                    if (value.isEmpty && !_archived) {
                      return [
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: StateView(
                            icon: Icons.auto_stories_outlined,
                            title: 'İlk rehberini ekle',
                            body: 'Evde bildiğin bir düzeni yazarak, sesle ya da bir şablonla rehbere dönüştür.',
                            actionLabel: 'Şablonla başla',
                            action: () => context.push('/guide/new?template=pick'),
                          ),
                        ),
                      ];
                    }
                    if (list.isEmpty) {
                      return [const SliverFillRemaining(hasScrollBody: false, child: StateView(icon: Icons.search_off_rounded, title: 'Sonuç yok', body: 'Farklı bir kelime ya da filtre dene.'))];
                    }
                    return [
                      SliverList.separated(
                        itemCount: list.length,
                        separatorBuilder: (_, _) => const Divider(indent: kSide, endIndent: kSide),
                        itemBuilder: (context, i) => _GuideTile(guide: list[i], members: members, onTag: (t) => setState(() => _tag = t)),
                      ),
                    ];
                  }(),
                AsyncError(:final error) => [SliverFillRemaining(hasScrollBody: false, child: StateView.error(error, onRetry: () => ref.invalidate(guidesProvider(h.id))))],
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

class _GuideTile extends StatelessWidget {
  const _GuideTile({required this.guide, required this.members, required this.onTag});
  final Guide guide;
  final List<Member> members;
  final ValueChanged<String> onTag;

  @override
  Widget build(BuildContext context) {
    final editor = members.where((m) => m.userId == guide.updatedBy).map((m) => m.name).firstOrNull;
    final vis = switch (guide.visibility) { GuideVisibility.private => Icons.lock_outline_rounded, GuideVisibility.selected => Icons.group_outlined, GuideVisibility.household => null };
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: kSide, vertical: 4),
      leading: Container(
        width: 44, height: 44,
        decoration: BoxDecoration(color: guide.pinned ? Brand.gold.withValues(alpha: 0.25) : context.c.panel, borderRadius: BorderRadius.circular(14)),
        child: Icon(guide.pinned ? Icons.push_pin_rounded : Icons.menu_book_outlined, color: context.c.label, semanticLabel: guide.pinned ? 'Sabitlenmiş' : null),
      ),
      title: Row(children: [
        Flexible(child: Text(guide.title, style: context.t.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis)),
        if (vis != null) ...[const SizedBox(width: 6), Icon(vis, size: 16, color: context.c.muted, semanticLabel: guide.visibility == GuideVisibility.private ? 'Sadece sen' : 'Seçili üyeler')],
      ]),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          [guideCategories[guide.category] ?? 'Genel', '${guide.steps.length} adım', if (guide.updatedAt != null) '${editor ?? ''} ${trRelative(guide.updatedAt!, DateTime.now())}'.trim()].join(' · '),
          style: context.t.bodySmall,
        ),
        if (guide.tags.isNotEmpty)
          Wrap(spacing: 6, children: [
            for (final t in guide.tags.take(3))
              InkWell(onTap: () => onTag(t), child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text('#$t', style: context.t.bodySmall?.copyWith(color: context.c.label)))),
          ]),
      ]),
      onTap: () => context.push('/guides/${guide.id}'),
    );
  }
}
