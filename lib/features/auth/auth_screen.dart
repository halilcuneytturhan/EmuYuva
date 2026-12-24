import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/widgets.dart';
import '../splash/splash_screen.dart';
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
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(28, 0, 28, 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: math.max(0, box.maxHeight - 24)),
                // Alttaki boşluk üstten büyük: içerik gözün baktığı yerde, üst başlıkla dengeli durur.
                child: Padding(
                  padding: const EdgeInsets.only(bottom: kToolbarHeight),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Center(
                      child: Container(
                        width: 112,
                        height: 112,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: Brand.burgundy, borderRadius: BorderRadius.circular(30)),
                        child: const BrandLogo(width: 82),
                      ),
                    ),
                    const SizedBox(height: 26),
                    Text(next == null ? 'Tekrar hoş geldin' : 'Hesabını aç', textAlign: TextAlign.center, style: context.t.headlineMedium),
                    const SizedBox(height: 12),
                    Text(
                      next == null ? 'Yuvanı daha önce Apple ile kaydettiysen kaldığın yerden devam et.' : 'Devam etmek için hesabını aç. Şifre gerekmez.',
                      textAlign: TextAlign.center,
                      style: context.t.bodyLarge?.copyWith(color: context.c.muted, height: 1.45),
                    ),
                    const SizedBox(height: 30),
                    if (ref.watch(appleSupportedProvider))
                      AppleButton(onPressed: () => _signIn(context, ref))
                    else
                      Panel(child: Text(appleOnlyOnIphone, textAlign: TextAlign.center, style: context.t.bodyMedium)),
                    const SizedBox(height: 22),
                    const LegalNotice(),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}
