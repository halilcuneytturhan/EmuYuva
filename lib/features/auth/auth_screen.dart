import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/widgets.dart';
import 'account.dart';
import 'apple_button.dart';
import 'legal_notice.dart';

/// Apple hesabına kaydedilmiş yuvaya giriş. [next] doluysa hesapsız başlama
/// kapalıdır; kullanıcı buradan hesap açıp kaldığı yere döner.
class AuthScreen extends ConsumerWidget {
  const AuthScreen({super.key, this.next});
  final String? next;

  Future<void> _signIn(BuildContext context, WidgetRef ref) async {
    // Oturum açılınca bu ekran kapanabilir; gerekenler önceden alınır.
    final router = GoRouter.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final service = ref.read(accountServiceProvider);
    try {
      final token = await service.appleToken();
      if (token == null) return;
      final isNew = await service.signInWithApple(token);
      container
        ..invalidate(appModeProvider)
        ..invalidate(householdsProvider);
      if (next != null) {
        router.go(next!);
      } else if (isNew) {
        // Bu Apple hesabında yuva yok: adını sorup yuva açtırırız, geri dönünce davet seçilebilir.
        router.go('/setup');
        router.push('/start');
      } else {
        router.go('/home');
      }
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, 32), children: [
            Text(next == null ? 'Giriş yap' : 'Hesabını aç', style: context.t.headlineMedium),
            const SizedBox(height: 8),
            Text(
              next == null ? 'Yuvanı daha önce Apple ile kaydettiysen buradan geri dön.' : 'Devam etmek için hesabını aç. Şifre gerekmez.',
              style: context.t.bodyMedium?.copyWith(color: context.c.muted),
            ),
            const SizedBox(height: 24),
            if (ref.watch(appleSupportedProvider))
              AppleButton(onPressed: () => _signIn(context, ref))
            else
              Panel(child: Text(appleOnlyOnIphone, style: context.t.bodyMedium)),
            const SizedBox(height: 24),
            const LegalNotice(),
          ]),
        ),
      );
}
