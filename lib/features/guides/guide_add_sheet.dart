import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/config.dart';
import '../../core/widgets.dart';
import '../auth/account.dart';

/// Rehberler sekmesinin "+" düğmesi: doğrudan yazma ekranı; sesle anlatma
/// açıksa önce tek soruluk seçim. Ücretli yapay zekâ kotası sınırsız hesapla
/// aşılmasın diye hesapsız kullanıcıya ses seçeneği sunulmaz (sunucu da reddeder).
Future<void> addGuide(BuildContext context, WidgetRef ref) async {
  var route = '/guide/new';
  if (AppConfig.aiEnabled && ref.read(accountProvider)?.guest != true) {
    final choice = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SectionLabel('Nasıl ekleyelim?'),
          ListTile(leading: const Icon(Icons.mic_none_rounded), title: const Text('Sesle anlat'), onTap: () => Navigator.pop(c, '/guide/voice')),
          ListTile(leading: const Icon(Icons.edit_note_rounded), title: const Text('Rehber yaz'), onTap: () => Navigator.pop(c, '/guide/new')),
          const SizedBox(height: 12),
        ]),
      ),
    );
    if (choice == null || !context.mounted) return;
    route = choice;
  }
  await context.push(route);
}
