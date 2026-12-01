import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/glass_nav.dart';
import '../../core/widgets.dart';

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  static const _items = [
    NavEntry(Icons.cottage_outlined, Icons.cottage_rounded, 'Yuvam'),
    NavEntry(Icons.menu_book_outlined, Icons.menu_book_rounded, 'Rehberler'),
    NavEntry(Icons.check_circle_outline_rounded, Icons.check_circle_rounded, 'İşler'),
    NavEntry(Icons.people_outline_rounded, Icons.people_rounded, 'Ailem'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(syncControllerProvider);
    final demo = ref.watch(appModeProvider) == AppMode.demo;
    final online = ref.watch(connectivityProvider).value ?? true;
    return Scaffold(
      extendBody: true,
      body: Column(children: [
        if (demo) const _Banner(text: 'Örnek yuvadasın · Bu veriler gerçek değil ve kaydedilmez', icon: Icons.science_outlined),
        if (!online && !demo) const _Banner(text: 'Çevrimdışı · Değişiklikler bağlantı gelince gönderilecek', icon: Icons.cloud_off_rounded),
        Expanded(child: shell),
      ]),
      bottomNavigationBar: GlassNavBar(
        items: _items,
        selectedIndex: shell.currentIndex,
        onSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        onAdd: () => showAddSheet(context),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.text, required this.icon});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Material(
        color: Brand.gold,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: kSide, vertical: 8),
            child: Row(children: [
              Icon(icon, size: 18, color: Brand.burgundyDeep),
              const SizedBox(width: 8),
              Expanded(child: Text(text, style: const TextStyle(color: Brand.burgundyDeep, fontWeight: FontWeight.w700, fontSize: 13))),
            ]),
          ),
        ),
      );
}

/// Ekle düğmesi: rehber (yazarak, sesle, şablonla) veya iş.
void showAddSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (c) {
      Widget item(IconData icon, String title, String sub, String route) => ListTile(
            leading: Container(
              width: 44, height: 44,
              decoration: BoxDecoration(color: c.c.panel, borderRadius: BorderRadius.circular(14)),
              child: Icon(icon, color: c.c.label),
            ),
            title: Text(title, style: c.t.titleMedium),
            subtitle: Text(sub, style: c.t.bodySmall),
            onTap: () {
              Navigator.pop(c);
              context.push(route);
            },
          );
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SectionLabel('Yeni rehber'),
            item(Icons.edit_note_rounded, 'Yazarak', 'Adım adım kendin yaz', '/guide/new'),
            item(Icons.mic_none_rounded, 'Sesle anlat', 'Anlat, metne dönüşsün, sen düzelt', '/guide/voice'),
            item(Icons.dashboard_customize_outlined, 'Şablondan başla', 'Hazır bir yapıyla başla', '/guide/new?template=pick'),
            const SectionLabel('Yeni iş'),
            item(Icons.add_task_rounded, 'İş ekle', 'Sorumlu, tarih ve tekrar belirle', '/task/new'),
          ]),
        ),
      );
    },
  );
}
