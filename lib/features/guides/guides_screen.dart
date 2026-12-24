import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/glass_nav.dart';
import '../../core/turkish.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../ads/ads.dart';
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
                      const SliverToBoxAdapter(child: SizedBox(height: 14)),
                      SliverList.separated(
                        itemCount: list.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, i) => _GuideTile(guide: list[i], onTag: (t) => setState(() => _tag = t)),
                      ),
                    ];
                  }(),
                AsyncError(:final error) => [SliverFillRemaining(hasScrollBody: false, child: StateView.error(error, onRetry: () => ref.invalidate(guidesProvider(h.id))))],
                _ => [const SliverFillRemaining(hasScrollBody: false, child: LoadingView())],
              },
              if (guides.value?.isNotEmpty ?? false) const SliverToBoxAdapter(child: AdBanner()),
              SliverToBoxAdapter(child: SizedBox(height: GlassNavBar.reservedHeight(context) + 16)),
            ]),
          );
        },
      ),
    );
  }
}

/// Rehber kartı: türün simgesi, başlık, altında tür ve adım sayısı.
class _GuideTile extends StatelessWidget {
  const _GuideTile({required this.guide, required this.onTag});
  final Guide guide;
  final ValueChanged<String> onTag;

  static const _gold = (Color(0xFFF2D9A0), Color(0xFF5B3A00));
  static const _rose = (Color(0xFFF3CBD6), Color(0xFF7A1636));
  static const _green = (Color(0xFFCFE3D7), Color(0xFF234F3B));

  static (IconData, (Color, Color)) _look(String category) => switch (category) {
        'konum' => (Icons.place_outlined, _green),
        'cihaz' => (Icons.settings_remote_outlined, _gold),
        'alisveris' => (Icons.shopping_basket_outlined, _gold),
        'evcil' => (Icons.pets_outlined, _rose),
        'rutin' => (Icons.event_repeat_outlined, _green),
        'destek' => (Icons.volunteer_activism_outlined, _rose),
        'iletisim' => (Icons.contact_phone_outlined, _green),
        _ => (Icons.menu_book_outlined, _gold),
      };

  @override
  Widget build(BuildContext context) {
    final (icon, (bg, fg)) = _look(guide.category);
    final vis = switch (guide.visibility) { GuideVisibility.private => Icons.lock_outline_rounded, GuideVisibility.selected => Icons.group_outlined, GuideVisibility.household => null };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: kSide),
      child: Panel(
        padding: const EdgeInsets.all(14),
        onTap: () => context.push('/guides/${guide.id}'),
        child: Row(children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(15)),
            child: Icon(icon, size: 26, color: fg),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(guide.title, style: context.t.titleMedium?.copyWith(height: 1.25), maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 5),
              Text('${guideCategories[guide.category] ?? 'Genel'} · ${guide.steps.length} adım', style: context.t.bodySmall),
              if (guide.tags.isNotEmpty)
                Wrap(spacing: 10, children: [
                  for (final t in guide.tags.take(3))
                    InkWell(onTap: () => onTag(t), child: Padding(padding: const EdgeInsets.only(top: 6), child: Text('#$t', style: context.t.bodySmall?.copyWith(color: context.c.label)))),
                ]),
            ]),
          ),
          if (vis != null) ...[const SizedBox(width: 8), Icon(vis, size: 18, color: context.c.muted, semanticLabel: guide.visibility == GuideVisibility.private ? 'Sadece sen' : 'Seçili üyeler')],
          if (guide.pinned) ...[const SizedBox(width: 8), const Icon(Icons.push_pin_rounded, size: 18, color: Brand.goldDeep, semanticLabel: 'Sabitlenmiş')],
          const SizedBox(width: 4),
          Icon(Icons.chevron_right_rounded, color: context.c.muted),
        ]),
      ),
    );
  }
}
