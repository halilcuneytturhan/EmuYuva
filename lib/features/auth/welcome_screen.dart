import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/config.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../splash/splash_screen.dart';

/// Kısa tanıtım + üç seçenek: yuva oluştur, davetle katıl, örnek yuvayı keşfet.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});
  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SplashScreen.background,
      body: SafeArea(
        child: Column(children: [
          const SizedBox(height: 12),
          SizedBox(height: 150, child: AspectRatio(aspectRatio: logoAspect, child: const AnimatedLogo(progress: 1))),
          const Spacer(),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 32),
            child: Text('Evdeki bilgi ve işler\nbirlikte yürüsün.',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'InterTight', fontWeight: FontWeight.w900, fontSize: 28, height: 1.15, color: Brand.cream)),
          ),
          const SizedBox(height: 12),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 32),
            child: Text('Nasıl yapıldığını yaz, işleri paylaş, gerektiğinde devret.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: Colors.white70)),
          ),
          const Spacer(),
          Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 16), child: _Choices(onDemo: _startDemo)),
        ]),
      ),
    );
  }

  void _startDemo() {
    ref.read(demoModeProvider.notifier).set(true);
    context.go('/home');
  }
}

class _Choices extends StatelessWidget {
  const _Choices({required this.onDemo});
  final VoidCallback onDemo;

  @override
  Widget build(BuildContext context) {
    final noBackend = !AppConfig.hasSupabase;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: Brand.gold, foregroundColor: Brand.burgundyDeep),
        onPressed: noBackend ? null : () => context.push('/auth?next=/create'),
        child: const Text('Yuva oluştur'),
      ),
      const SizedBox(height: 10),
      OutlinedButton(
        style: OutlinedButton.styleFrom(foregroundColor: Brand.cream, side: const BorderSide(color: Colors.white30, width: 1.4)),
        onPressed: noBackend ? null : () => context.push('/auth?next=/join'),
        child: const Text('Davetle yuvaya katıl'),
      ),
      const SizedBox(height: 4),
      TextButton(onPressed: onDemo, style: TextButton.styleFrom(foregroundColor: Brand.gold), child: const Text('Örnek yuvayı keşfet')),
      if (noBackend)
        const Text('Sunucu bağlantısı yapılandırılmadı (SUPABASE_URL). Yalnızca örnek yuva kullanılabilir.',
            textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 12.5)),
      TextButton(
        onPressed: () => context.push('/auth'),
        style: TextButton.styleFrom(foregroundColor: Colors.white70),
        child: const Text('Zaten hesabım var · Giriş yap'),
      ),
    ]);
  }
}
