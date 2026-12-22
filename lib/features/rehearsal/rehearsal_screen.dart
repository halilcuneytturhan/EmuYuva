import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/turkish.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';

/// Prova alanları ve somut sorular. Yapay zekâ gerekmez; çevrimdışı çalışır.
class RehearsalArea {
  const RehearsalArea(this.id, this.title, this.icon, this.category, this.questions);
  final String id, title, category;
  final IconData icon;
  final List<String> questions;
}

const _common = ['Bu işi kim yapabilir?', 'Başlamak için hangi bilgi gerekiyor?', 'Gerekli eşya nerede?', 'Ne sıklıkla yapılıyor?', 'Bir sorun olursa kime ulaşılır?'];

const rehearsalAreas = [
  RehearsalArea('home', 'Evin düzeni', Icons.cottage_outlined, 'rutin', ['Faturalar ne zaman, nasıl ödeniyor?', 'Sigorta kutusu ve vanalar nerede?', ..._common]),
  RehearsalArea('shopping', 'Alışveriş', Icons.shopping_basket_outlined, 'alisveris', ['Düzenli neler alınıyor?', 'Hangi marka / boyut tercih ediliyor?', ..._common]),
  RehearsalArea('care', 'Günlük destek', Icons.volunteer_activism_outlined, 'destek', ['Hangi günler, hangi saatlerde destek gerekiyor?', 'Randevular nerede not ediliyor?', ..._common]),
  RehearsalArea('pet', 'Evcil hayvan', Icons.pets_outlined, 'evcil', ['Mama ne zaman, ne kadar veriliyor?', 'Veteriner kim?', ..._common]),
  RehearsalArea('devices', 'Cihazlar ve eşyalar', Icons.devices_other_outlined, 'cihaz', ['Hangi cihazın kullanımını yalnız sen biliyorsun?', 'Garanti belgeleri nerede?', ..._common]),
  RehearsalArea('custom', 'Kendi konum', Icons.edit_outlined, 'genel', _common),
];

class RehearsalScreen extends ConsumerStatefulWidget {
  const RehearsalScreen({super.key});
  @override
  ConsumerState<RehearsalScreen> createState() => _RehearsalScreenState();
}

class _RehearsalScreenState extends ConsumerState<RehearsalScreen> {
  RehearsalArea? _area;
  final _custom = TextEditingController();
  final Map<int, TextEditingController> _answers = {};
  final Set<int> _unknown = {};
  int _index = 0;
  bool _done = false;

  @override
  void dispose() {
    _custom.dispose();
    for (final c in _answers.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _c(int i) => _answers.putIfAbsent(i, TextEditingController.new);

  @override
  Widget build(BuildContext context) {
    final h = ref.watch(activeHouseholdProvider).value;
    return PopScope(
      canPop: _area == null || _done,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _index > 0 ? _index-- : _area = null);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Eksik bilgi provası')),
        body: SafeArea(
          child: h == null
              ? const LoadingView()
              : _area == null
                  ? _pickArea(context, h)
                  : _done
                      ? _summary(context, h)
                      : _question(context),
        ),
      ),
    );
  }

  Widget _pickArea(BuildContext context, Household h) {
    final guides = ref.watch(guidesProvider(h.id)).value ?? const [];
    final openFb = ref.watch(openFeedbackProvider(h.id)).value ?? 0;
    return ListView(padding: const EdgeInsets.all(kSide), children: [
      BandCard(
        band: Band.plum,
        child: const Text('Bir hafta boyunca evdeki işleri takip edemesen, diğerleri nerede zorlanır?',
            style: TextStyle(fontFamily: 'InterTight', fontWeight: FontWeight.w900, fontSize: 22, height: 1.2)),
      ),
      const SizedBox(height: 8),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          [if (openFb > 0) '$openFb açık eksik bilgi var', '${guides.length} rehber'].join(' · '),
          style: context.t.bodySmall,
        ),
      ),
      const SectionLabelNoPad('Bir alan seç'),
      for (final a in rehearsalAreas)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Panel(
            onTap: () => setState(() {
              _area = a;
              _index = a.id == 'custom' ? -1 : 0;
            }),
            child: Row(children: [
              Icon(a.icon, color: context.c.label),
              const SizedBox(width: 14),
              Expanded(child: Text(a.title, style: context.t.titleMedium)),
              Icon(Icons.chevron_right_rounded, color: context.c.muted),
            ]),
          ),
        ),
    ]);
  }

  Widget _question(BuildContext context) {
    final a = _area!;
    if (_index == -1) {
      return ListView(padding: const EdgeInsets.all(kSide), children: [
        Text('Hangi konu?', style: context.t.headlineSmall),
        const SizedBox(height: 12),
        TextField(controller: _custom, autofocus: true, decoration: const InputDecoration(hintText: 'Örn. Bahçe sulama')),
        const SizedBox(height: 16),
        FilledButton(onPressed: () => _custom.text.trim().isEmpty ? null : setState(() => _index = 0), child: const Text('Devam')),
      ]);
    }
    final q = a.questions[_index];
    final last = _index == a.questions.length - 1;
    return ListView(
      padding: EdgeInsets.fromLTRB(kSide, kSide, kSide, kSide + MediaQuery.viewInsetsOf(context).bottom),
      children: [
        Semantics(label: 'Soru ${_index + 1} / ${a.questions.length}', child: LinearProgressIndicator(value: (_index + 1) / a.questions.length, color: Brand.gold, backgroundColor: context.c.panel, minHeight: 4, borderRadius: BorderRadius.circular(4))),
        const SizedBox(height: 20),
        Text(trUpper(a.id == 'custom' ? _custom.text : a.title), style: context.t.labelSmall),
        const SizedBox(height: 6),
        Text(q, style: context.t.headlineSmall),
        const SizedBox(height: 16),
        TextField(
          key: ValueKey(_index),
          controller: _c(_index),
          autofocus: true,
          minLines: 3,
          maxLines: 6,
          enabled: !_unknown.contains(_index),
          decoration: const InputDecoration(hintText: 'Kısaca yaz'),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _unknown.contains(_index),
          onChanged: (v) => setState(() => v! ? _unknown.add(_index) : _unknown.remove(_index)),
          title: const Text('Bunu benden başka kimse bilmiyor / emin değilim'),
        ),
        const SizedBox(height: 12),
        Row(children: [
          if (_index > 0) Expanded(child: OutlinedButton(onPressed: () => setState(() => _index--), child: const Text('Geri'))),
          if (_index > 0) const SizedBox(width: 10),
          Expanded(child: FilledButton(onPressed: () => setState(() => last ? _done = true : _index++), child: Text(last ? 'Bitir' : 'Sonraki'))),
        ]),
      ],
    );
  }

  Widget _summary(BuildContext context, Household h) {
    final a = _area!;
    final topic = a.id == 'custom' ? _custom.text.trim() : a.title;
    final gaps = [for (var i = 0; i < a.questions.length; i++) if (_unknown.contains(i) || _c(i).text.trim().isEmpty) a.questions[i]];
    final answered = [for (var i = 0; i < a.questions.length; i++) if (!_unknown.contains(i) && _c(i).text.trim().isNotEmpty) (a.questions[i], _c(i).text.trim())];
    return ListView(padding: const EdgeInsets.all(kSide), children: [
      Text(topic, style: context.t.headlineMedium),
      const SizedBox(height: 16),
      if (gaps.isNotEmpty)
        BandCard(
          band: Band.gold,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${gaps.length} EKSİK NOKTA', style: const TextStyle(fontFamily: mono, fontWeight: FontWeight.w700, fontSize: 11.5, letterSpacing: 1.2)),
            for (final g in gaps) Padding(padding: const EdgeInsets.only(top: 6), child: Text('• $g')),
          ]),
        )
      else
        Panel(child: Text('Bu alandaki bütün sorulara cevap verdin.', style: context.t.bodyMedium)),
      const SizedBox(height: 20),
      FilledButton.icon(
        icon: const Icon(Icons.menu_book_rounded),
        label: const Text('Cevaplardan rehber oluştur'),
        onPressed: () async {
          await _save(h, topic, answered, gaps);
          if (!context.mounted) return;
          context.pushReplacement('/guide/new', extra: {
            'title': topic,
            'category': a.category,
            'steps': [for (final (q, ans) in answered) '$q $ans'],
            'open_questions': gaps,
          });
        },
      ),
      const SizedBox(height: 10),
      OutlinedButton(
        onPressed: () async {
          await _save(h, topic, answered, gaps);
          if (context.mounted) context.pop();
        },
        child: const Text('Kaydet ve kapat'),
      ),
      const SizedBox(height: 16),
      Text('Bir rehberi bir aile üyesine denetmek için rehberin sayfasındaki "Birine denet" düğmesini kullan.', style: context.t.bodySmall),
    ]);
  }

  Future<void> _save(Household h, String topic, List<(String, String)> answered, List<String> gaps) async {
    try {
      await ref.read(repoProvider).saveRehearsal(h.id, topic, [
        for (final (q, a) in answered) {'question': q, 'answer': a},
        for (final g in gaps) {'question': g, 'answer': ''},
      ]);
    } catch (_) {
      // Prova kaydı isteğe bağlıdır; çevrimdışıyken rehber akışı yine sürer.
    }
  }
}

class SectionLabelNoPad extends StatelessWidget {
  const SectionLabelNoPad(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 10),
        child: Semantics(header: true, child: Text(trUpper(text), style: context.t.labelMedium)),
      );
}
