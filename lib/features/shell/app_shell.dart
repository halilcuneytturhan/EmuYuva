import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/glass_nav.dart';
import '../../core/widgets.dart';
import '../tasks/quick_add_sheet.dart';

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
