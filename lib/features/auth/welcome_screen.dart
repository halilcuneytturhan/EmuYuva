import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/config.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../splash/splash_screen.dart';

/// Tek ekranlık giriş: açılıştaki logo yerinde kalır, altında tek cümle ve
/// tek büyük düğme. Diğer yollar (davet, giriş, örnek yuva) altta sade durur.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final noBackend = !AppConfig.hasSupabase;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: SplashScreen.background,
        body: SafeArea(
          child: LayoutBuilder(builder: (context, box) {
            final logoArea = (box.maxHeight * 0.54).clamp(240.0, 520.0);
            final w = (logoArea * 0.46).clamp(110.0, box.maxWidth * 0.5);
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  SizedBox(
                    height: logoArea,
                    width: double.infinity,
                    child: Stack(alignment: Alignment.center, children: [
                      Positioned.fill(child: HomeWheel(logoWidth: w, centerShift: 0)),
                      BrandLogo(width: w),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const Text('Evin işleri\nartık çok kolay.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontFamily: 'InterTight', fontWeight: FontWeight.w900, fontSize: 30, height: 1.12, color: Brand.cream)),
                      const SizedBox(height: 10),
                      const Text('İşi seç, kişiyi seç, ekle. Hepsi bu.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: Colors.white70)),
                      const SizedBox(height: 22),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: Brand.gold, foregroundColor: Brand.burgundyDeep, minimumSize: const Size(64, 58)),
                        onPressed: noBackend ? null : () => context.push('/auth?next=/create'),
                        child: const Text('Başla', style: TextStyle(fontSize: 18)),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(foregroundColor: Brand.cream, side: const BorderSide(color: Colors.white30, width: 1.4)),
                        onPressed: noBackend ? null : () => context.push('/auth?next=/join'),
                        child: const Text('Davetle katıl'),
                      ),
                      if (noBackend)
                        const Padding(
                          padding: EdgeInsets.only(top: 10),
                          child: Text('Sunucu bağlantısı yapılandırılmadı (SUPABASE_URL). Yalnızca örnek yuva kullanılabilir.',
                              textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 12.5)),
                        ),
                      Wrap(alignment: WrapAlignment.spaceBetween, children: [
                        TextButton(
                          onPressed: () => context.push('/auth'),
                          style: TextButton.styleFrom(foregroundColor: Colors.white70),
                          child: const Text('Giriş yap'),
                        ),
                        TextButton(
                          onPressed: () {
                            ref.read(demoModeProvider.notifier).set(true);
                            context.go('/home');
                          },
                          style: TextButton.styleFrom(foregroundColor: Brand.gold),
                          child: const Text('Örnek yuvayı keşfet'),
                        ),
                      ]),
                    ]),
                  ),
                ]),
              ),
            );
          }),
        ),
      ),
    );
  }
}
