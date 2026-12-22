import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/glass_nav.dart';
import '../../core/widgets.dart';
import '../family/invite_sheet.dart';
import '../guides/guide_add_sheet.dart';
import '../tasks/quick_add_sheet.dart';

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  static const _items = [
    NavEntry(Icons.cottage_outlined, Icons.cottage_rounded, 'Yuvam'),
    NavEntry(Icons.menu_book_outlined, Icons.menu_book_rounded, 'Rehberler'),
    NavEntry(Icons.people_outline_rounded, Icons.people_rounded, 'Ailem'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(syncControllerProvider);
    final demo = ref.watch(appModeProvider) == AppMode.demo;
    final online = ref.watch(connectivityProvider).value ?? true;
    final h = ref.watch(activeHouseholdProvider).value;
    // "+" bulunduğun sekmenin işini yapar: iş, rehber ya da davet.
    final (addLabel, onAdd) = switch (shell.currentIndex) {
      1 => ('Rehber ekle', () => addGuide(context, ref)),
      2 when h != null && h.canManage => ('Aileni davet et', () => showInviteSheet(context, ref, h.id, myRole: h.myRole)),
      _ => ('Yeni iş ekle', () => showAddSheet(context)),
    };
    return Scaffold(
      extendBody: true,
      body: Column(children: [
        if (demo)
          _Banner(
            text: 'Örnek yuvadasın · Kaydedilmez',
            icon: Icons.science_outlined,
            action: 'Çık',
            onAction: () {
              ref.read(demoModeProvider.notifier).set(false);
              context.go('/welcome');
            },
          ),
        if (!online && !demo) const _Banner(text: 'Çevrimdışı · Değişiklikler bağlantı gelince gönderilecek', icon: Icons.cloud_off_rounded),
        Expanded(child: shell),
      ]),
      bottomNavigationBar: GlassNavBar(
        items: _items,
        selectedIndex: shell.currentIndex,
        onSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        addLabel: addLabel,
        onAdd: onAdd,
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.text, required this.icon, this.action, this.onAction});
  final String text;
  final IconData icon;
  final String? action;
  final VoidCallback? onAction;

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
              if (action != null)
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Brand.burgundyDeep, foregroundColor: Brand.cream,
                    minimumSize: const Size(60, 44), padding: const EdgeInsets.symmetric(horizontal: 16)),
                  onPressed: onAction,
                  child: Text(action!),
                ),
            ]),
          ),
        ),
      );
}
