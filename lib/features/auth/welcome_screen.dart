import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/config.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/widgets.dart';
import '../splash/splash_screen.dart';

/// Kısa tanıtım + üç seçenek: yuva oluştur, davetle katıl, örnek yuvayı keşfet.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});
  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  final _page = PageController();
  int _index = 0;

  static const _slides = [
    ('Evdeki bilgi tek kişide kalmasın', 'Kombi nasıl açılır, yedek anahtar nerede, Pamuk ne zaman yer… Bildiğin düzeni sesle ya da yazarak rehbere dönüştür.', Band.burgundy, Icons.menu_book_rounded),
    ('İşler birlikte yürüsün', 'Tekrarlayan işleri paylaş. Seyahate ya da yoğun bir haftaya girdiğinde bir dokunuşla devret.', Band.gold, Icons.swap_horiz_rounded),
    ('Eksik bilgiyi önceden bul', 'Eksik bilgi provasıyla bir aile üyesi rehberi dener; takıldığı yer hemen görünür.', Band.plum, Icons.fact_check_outlined),
  ];

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final last = _index == _slides.length - 1;
    return Scaffold(
      backgroundColor: SplashScreen.background,
      body: SafeArea(
        child: Column(children: [
          const SizedBox(height: 12),
          SizedBox(height: 92, child: AspectRatio(aspectRatio: logoAspect, child: const AnimatedLogo(progress: 1))),
          Expanded(
            child: PageView.builder(
              controller: _page,
              itemCount: _slides.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) {
                final s = _slides[i];
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
                  child: BandCard(
                    band: s.$3,
                    padding: const EdgeInsets.all(24),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(s.$4, size: 34),
                      const SizedBox(height: 18),
                      Text(s.$1, style: TextStyle(fontFamily: 'InterTight', fontWeight: FontWeight.w900, fontSize: 26, height: 1.12, color: s.$3.onColor)),
                      const SizedBox(height: 12),
                      Text(s.$2, style: TextStyle(fontSize: 16, height: 1.45, color: s.$3.onColor.withValues(alpha: 0.9))),
                    ]),
                  ),
                );
              },
            ),
          ),
          Semantics(
            label: 'Tanıtım ${_index + 1} / ${_slides.length}',
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < _slides.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: i == _index ? 22 : 8,
                  height: 8,
                  decoration: BoxDecoration(color: i == _index ? Brand.gold : Colors.white24, borderRadius: BorderRadius.circular(8)),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
            child: last ? _Choices(onDemo: _startDemo) : Row(children: [
              TextButton(
                onPressed: () => _page.animateToPage(_slides.length - 1, duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
                style: TextButton.styleFrom(foregroundColor: Brand.cream),
                child: const Text('Atla'),
              ),
              const Spacer(),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Brand.gold, foregroundColor: Brand.burgundyDeep),
                onPressed: () => _page.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
                child: const Text('Devam'),
              ),
            ]),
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
