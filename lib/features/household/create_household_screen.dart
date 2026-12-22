import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/errors.dart';
import '../../core/widgets.dart';
import '../settings/settings_screens.dart';

/// Gerçek hesapta henüz yuva yoksa gösterilir.
class SetupChoiceScreen extends ConsumerWidget {
  const SetupChoiceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(actions: [
          TextButton(
            // Hesapsız kullanıcı çıkınca hesabına dönemez; ortak akış önce uyarır.
            onPressed: () => signOut(context, ref),
            child: const Text('Çıkış yap'),
          ),
        ]),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(kSide), children: [
            Text('Yuvanı hazırlayalım', style: context.t.headlineMedium),
            const SizedBox(height: 8),
            Text('Kendi yuvanı oluşturabilir ya da sana gönderilen bir davetle katılabilirsin.', style: context.t.bodyMedium?.copyWith(color: context.c.muted)),
            const SizedBox(height: 24),
            BandCard(
              band: Band.burgundy,
              onTap: () => context.push('/create'),
              semanticLabel: 'Yuva oluştur',
              child: const _ChoiceBody(Icons.cottage_rounded, 'Yuva oluştur', 'Adını ver, istersen aileni davet et.'),
            ),
            const SizedBox(height: 14),
            BandCard(
              band: Band.gold,
              onTap: () => context.push('/join'),
              semanticLabel: 'Davetle katıl',
              child: const _ChoiceBody(Icons.key_rounded, 'Davetle katıl', 'Sana gelen davet kodunu gir.'),
            ),
          ]),
        ),
      );
}

class _ChoiceBody extends StatelessWidget {
  const _ChoiceBody(this.icon, this.title, this.sub);
  final IconData icon;
  final String title, sub;
  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, size: 30),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            const SizedBox(height: 4),
            Text(sub, style: const TextStyle(fontSize: 14)),
          ]),
        ),
        const Icon(Icons.chevron_right_rounded),
      ]);
}

class CreateHouseholdScreen extends ConsumerStatefulWidget {
  const CreateHouseholdScreen({super.key});
  @override
  ConsumerState<CreateHouseholdScreen> createState() => _CreateHouseholdScreenState();
}

class _CreateHouseholdScreenState extends ConsumerState<CreateHouseholdScreen> {
  final _name = TextEditingController(text: 'Bizim Ev');
  final _form = GlobalKey<FormState>();
  String _tz = 'Europe/Istanbul';

  static const _zones = ['Europe/Istanbul', 'Europe/Berlin', 'Europe/London', 'Europe/Amsterdam', 'Europe/Paris', 'Asia/Dubai', 'America/New_York', 'Asia/Baku'];

  @override
  void initState() {
    super.initState();
    FlutterTimezone.getLocalTimezone().then((tz) {
      if (mounted) setState(() => _tz = tz.identifier);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (!_form.currentState!.validate()) return;
    try {
      final id = await ref.read(repoProvider).createHousehold(_name.text.trim(), _tz);
      await ref.read(activeHouseholdIdProvider.notifier).select(id);
      ref.invalidate(householdsProvider);
      // Yeni yuva listeye girmeden ana ekrana geçilirse kurulum ekranına dönülür.
      // Yuva artık oluştu: liste yenilenemese de burada kalınmaz (ikinci kez oluşturulmasın).
      try {
        await ref.read(householdsProvider.future);
      } catch (_) {}
      if (mounted) context.go('/home');
    } catch (e) {
      if (AppError.from(e).code == 'limit_households' && await _openExisting()) return;
      if (mounted) showError(context, e);
    }
  }

  /// Yuva önceden açılmış ama liste eski kalmış olabilir: yenileyip var olanı açar.
  Future<bool> _openExisting() async {
    try {
      final list = await ref.refresh(householdsProvider.future);
      if (list.isEmpty) return false;
      if (mounted) context.go('/home');
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final zones = {..._zones, _tz}.toList();
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, kSide), children: [
            Text('Yuvanın adı ne olsun?', style: context.t.headlineMedium),
            const SizedBox(height: 8),
            Text('Böyle kalabilir, sonra da değiştirebilirsin.', style: context.t.bodyMedium?.copyWith(color: context.c.muted)),
            const SizedBox(height: 24),
            TextFormField(
              controller: _name,
              maxLength: 60,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Yuva adı'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Yuvana bir ad ver' : null,
            ),
            const SizedBox(height: 12),
            BusyButton(label: 'Yuvamı aç', onPressed: _create),
            const SizedBox(height: 12),
            MoreOptions(title: 'Saat dilimi', children: [
              DropdownButtonFormField<String>(
                key: ValueKey(_tz),
                initialValue: _tz,
                isExpanded: true,
                decoration: const InputDecoration(helperText: 'Hatırlatmalar bu saat dilimine göre gelir.'),
                items: [for (final z in zones) DropdownMenuItem(value: z, child: Text(z))],
                onChanged: (v) => setState(() => _tz = v ?? _tz),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
