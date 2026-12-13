import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/config.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../splash/splash_screen.dart';

/// Uygulamayı tanıtan kısa kaydırmalı giriş; son sayfada üç seçenek:
/// yuva oluştur, davetle katıl, örnek yuvayı keşfet.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});
  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _IntroPage {
  const _IntroPage(this.icon, this.title, this.body);
  final IconData icon;
  final String title, body;
}

const _pages = [
  _IntroPage(Icons.menu_book_rounded, 'Evin bilgisi\ntek yerde', 'Kombinin ayarından ilaç saatlerine; nasıl yapıldığını adım adım yaz, sesle anlat, fotoğrafla göster.'),
  _IntroPage(Icons.checklist_rounded, 'İşler adil\npaylaşılsın', 'Görevleri ailene ata, tekrarlayan işleri planla, zamanı gelince hatırlatma al.'),
  _IntroPage(Icons.swap_horiz_rounded, 'Gerektiğinde\nkolayca devret', 'Biri yokken diğeri rehberi açar, işi devralır. Kimse "bu nasıl yapılıyordu?" demez.'),
];

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  final _ctrl = PageController();
  int _index = 0;

  bool get _last => _index == _pages.length;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _go(int i) => _ctrl.animateToPage(i, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SplashScreen.background,
      body: SafeArea(
        child: Column(children: [
          SizedBox(
            height: 48,
            child: Align(
              alignment: Alignment.centerRight,
              child: AnimatedOpacity(
                opacity: _last ? 0 : 1,
                duration: const Duration(milliseconds: 200),
                child: TextButton(
                  onPressed: _last ? null : () => _go(_pages.length),
                  style: TextButton.styleFrom(foregroundColor: Colors.white70),
                  child: const Text('Geç'),
                ),
              ),
            ),
          ),
          Expanded(
            child: PageView(
              controller: _ctrl,
              onPageChanged: (i) => setState(() => _index = i),
              children: [
                for (final p in _pages) _IntroView(page: p),
                _FinalView(onDemo: _startDemo),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i <= _pages.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: i == _index ? 22 : 8,
                  height: 8,
                  decoration: BoxDecoration(color: i == _index ? Brand.gold : Colors.white24, borderRadius: BorderRadius.circular(4)),
                ),
            ]),
          ),
          if (!_last)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Brand.gold, foregroundColor: Brand.burgundyDeep),
                  onPressed: () => _go(_index + 1),
                  child: const Text('Devam'),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  void _startDemo() {
    ref.read(demoModeProvider.notifier).set(true);
    context.go('/home');
  }
}

class _IntroView extends StatelessWidget {
  const _IntroView({required this.page});
  final _IntroPage page;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            width: 132,
            height: 132,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.06),
              border: Border.all(color: Brand.gold.withValues(alpha: 0.35), width: 1.5),
            ),
            child: Icon(page.icon, size: 60, color: Brand.gold),
          ),
          const SizedBox(height: 36),
          Text(page.title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontFamily: 'InterTight', fontWeight: FontWeight.w900, fontSize: 30, height: 1.15, color: Brand.cream)),
          const SizedBox(height: 14),
          Text(page.body, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.45, color: Colors.white70)),
            ]),
          ),
        ),
      );
}

class _FinalView extends StatelessWidget {
  const _FinalView({required this.onDemo});
  final VoidCallback onDemo;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(children: [
          const SizedBox(height: 8),
          const SizedBox(width: 140, child: BrandLogo()),
          const SizedBox(height: 24),
          const Text('Evdeki bilgi ve işler\nbirlikte yürüsün.',
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'InterTight', fontWeight: FontWeight.w900, fontSize: 26, height: 1.15, color: Brand.cream)),
          const SizedBox(height: 28),
          _Choices(onDemo: onDemo),
        ]),
      );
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
