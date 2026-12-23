import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/widgets.dart';
import 'account.dart';
import 'apple_button.dart';

/// Hesapsız başlayan kişi yuvasını Apple hesabına bağlayıp kalıcı yapar.
class SaveAccountScreen extends ConsumerWidget {
  const SaveAccountScreen({super.key});

  Future<void> _save(BuildContext context, WidgetRef ref) async {
    final service = ref.read(accountServiceProvider);
    try {
      final token = await service.appleToken();
      if (token == null) return;
      try {
        await service.linkApple(token);
      } on AppleAlreadyUsed {
        if (context.mounted) await _switch(context, ref, token);
        return;
      }
      if (!context.mounted) return;
      showSnack(context, 'Yuvan kaydedildi. Başka iPhone\'dan da girebilirsin.');
      context.pop();
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  /// Apple hesabı başka bir EmuYuva hesabına bağlı: yuvalar birleştirilmez, kullanıcı seçer.
  Future<void> _switch(BuildContext context, WidgetRef ref, AppleToken token) async {
    final ok = await confirm(context, 'Bu Apple hesabı zaten kayıtlı',
        'Bu Apple hesabıyla daha önce EmuYuva\'ya girilmiş. O hesaba geçersen şu an açık olan yuvana bu telefondan bir daha giremezsin.',
        ok: 'O hesaba geç', destructive: true);
    if (!ok || !context.mounted) return;
    final router = GoRouter.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    await ref.read(clearDeviceDataProvider)();
    await container.read(accountServiceProvider).signInWithApple(token);
    container
      ..invalidate(appModeProvider)
      ..invalidate(householdsProvider);
    router.go('/home');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(accountProvider);
    final (title, body) = switch (a) {
      null => ('Giriş yapılmamış', 'Hesabını kaydetmek için önce yuvanı aç.'),
      (guest: true, email: _) => ('Yuvanı kaydet', 'Telefonun değişirse yuvan kaybolmasın. Şifre gerekmez, Apple hesabınla onaylaman yeter.'),
      _ => ('Yuvan kayıtlı', 'Başka bir iPhone\'da "Giriş yap"a dokunup aynı Apple hesabıyla girebilirsin.'),
    };
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, kSide), children: [
          Text(title, style: context.t.headlineMedium),
          const SizedBox(height: 8),
          Text(body, style: context.t.bodyMedium?.copyWith(color: context.c.muted)),
          if (a?.guest ?? false) ...[
            const SizedBox(height: 24),
            if (ref.watch(appleSupportedProvider))
              AppleButton(onPressed: () => _save(context, ref))
            else
              Panel(child: Text(appleOnlyOnIphone, style: context.t.bodyMedium)),
          ],
        ]),
      ),
    );
  }
}
