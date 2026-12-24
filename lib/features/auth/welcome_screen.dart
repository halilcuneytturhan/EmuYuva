import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/config.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../splash/splash_screen.dart';

/// Tek ekranlık giriş: logo, tek cümle ve aynı boyda üç düğme (başla, davet,
/// giriş). Örnek yuva en altta, ortada durur.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final noBackend = !AppConfig.hasSupabase;
    final outlined = OutlinedButton.styleFrom(foregroundColor: Brand.cream, minimumSize: const Size(64, 58), side: const BorderSide(color: Colors.white30, width: 1.4));
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: SplashScreen.background,
        body: SafeArea(
          child: LayoutBuilder(builder: (context, box) {
            final logoArea = (box.maxHeight * 0.46).clamp(220.0, 460.0);
            final w = (logoArea * 0.5).clamp(110.0, box.maxWidth * 0.5);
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
                      const Text('İşe dokun, eklensin. Hepsi bu.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: Colors.white70)),
                      const SizedBox(height: 22),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: Brand.gold, foregroundColor: Brand.burgundyDeep, minimumSize: const Size(64, 58)),
                        onPressed: noBackend ? null : () => context.push('/start'),
                        child: const Text('Başla', style: TextStyle(fontSize: 18)),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        style: outlined,
                        onPressed: noBackend ? null : () => context.push('/join'),
                        child: const Text('Davetle katıl', style: TextStyle(fontSize: 18)),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        style: outlined,
                        onPressed: () => context.push('/auth'),
                        child: const Text('Giriş yap', style: TextStyle(fontSize: 18)),
                      ),
                      if (noBackend)
                        const Padding(
                          padding: EdgeInsets.only(top: 10),
                          child: Text('Sunucu bağlantısı yapılandırılmadı (SUPABASE_URL). Yalnızca örnek yuva kullanılabilir.',
                              textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 12.5)),
                        ),
                      const SizedBox(height: 10),
                      Center(
                        child: TextButton.icon(
                          onPressed: () {
                            ref.read(demoModeProvider.notifier).set(true);
                            context.go('/home');
                          },
                          style: TextButton.styleFrom(foregroundColor: Brand.gold),
                          icon: const Icon(Icons.visibility_outlined, size: 20),
                          label: const Text('Örnek yuvayı keşfet'),
                        ),
                      ),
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
