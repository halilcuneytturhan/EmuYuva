import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/widgets.dart';
import '../family/invite_sheet.dart';

/// Gerçek hesapta henüz yuva yoksa gösterilir.
class SetupChoiceScreen extends ConsumerWidget {
  const SetupChoiceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(actions: [
          TextButton(
            onPressed: () async {
              await ref.read(localStoreProvider).purgeAll();
              await Supabase.instance.client.auth.signOut();
            },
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
  final _name = TextEditingController();
  final _form = GlobalKey<FormState>();
  String _tz = 'Europe/Istanbul';
  String? _createdId;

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
      setState(() => _createdId = id);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _finish() {
    ref.invalidate(householdsProvider);
    context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final zones = {..._zones, _tz}.toList();
    return PopScope(
      canPop: _createdId == null,
      child: Scaffold(
        appBar: AppBar(title: Text(_createdId == null ? 'Yuva oluştur' : 'Aileni davet et')),
        body: SafeArea(
          child: _createdId == null
              ? Form(
                  key: _form,
                  child: ListView(padding: const EdgeInsets.all(kSide), children: [
                    TextFormField(
                      controller: _name,
                      autofocus: true,
                      maxLength: 60,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(labelText: 'Yuva adı', hintText: 'Örn. Bizim Ev'),
                      validator: (v) => (v ?? '').trim().isEmpty ? 'Yuvana bir ad ver' : null,
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: _tz,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Saat dilimi', helperText: 'Hatırlatmalar ve tarihler bu saat dilimine göre hesaplanır.'),
                      items: [for (final z in zones) DropdownMenuItem(value: z, child: Text(z))],
                      onChanged: (v) => setState(() => _tz = v ?? _tz),
                    ),
                    const SizedBox(height: 28),
                    BusyButton(label: 'Yuvayı oluştur', onPressed: _create),
                  ]),
                )
              : ListView(padding: const EdgeInsets.all(kSide), children: [
                  Text('Yuvan hazır', style: context.t.headlineSmall),
                  const SizedBox(height: 8),
                  Text('Birlikte yaşadığın kişileri şimdi davet edebilir ya da bu adımı atlayabilirsin.', style: context.t.bodyMedium?.copyWith(color: context.c.muted)),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    icon: const Icon(Icons.person_add_alt_1_rounded),
                    label: const Text('Davet oluştur'),
                    onPressed: () => showInviteSheet(context, ref, _createdId!),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(onPressed: _finish, child: const Text('Şimdilik atla')),
                ]),
        ),
      ),
    );
  }
}
