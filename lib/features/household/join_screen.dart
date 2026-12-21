import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../auth/account.dart';
import '../auth/legal_notice.dart';

/// Davet kodu → yuva önizlemesi → kabul.
class JoinScreen extends ConsumerStatefulWidget {
  const JoinScreen({super.key, this.initialCode});
  final String? initialCode;
  @override
  ConsumerState<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends ConsumerState<JoinScreen> {
  late final _code = TextEditingController(text: widget.initialCode ?? '');
  ({String householdName, int memberCount, MemberRole role, bool alreadyMember})? _preview;

  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  String get _normalized => _code.text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  Future<void> _check() async {
    if (_normalized.length < 8) {
      showSnack(context, 'Davet kodu 10 karakterdir.');
      return;
    }
    if (ref.read(appModeProvider) == AppMode.signedOut && _name.text.trim().isEmpty) {
      showSnack(context, 'Adını yaz.');
      return;
    }
    try {
      await ensureSession(ref, _name.text.trim());
      final p = await ref.read(repoProvider).previewInvite(_normalized);
      if (mounted) setState(() => _preview = p);
    } on GuestDisabled {
      if (mounted) context.push('/auth?next=${Uri.encodeQueryComponent('/join?code=$_normalized')}');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _accept() async {
    try {
      final id = await ref.read(repoProvider).acceptInvite(_normalized);
      await ref.read(activeHouseholdIdProvider.notifier).select(id);
      ref.invalidate(householdsProvider);
      if (mounted) context.go('/home');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _preview;
    final signedOut = ref.watch(appModeProvider) == AppMode.signedOut;
    final role = switch (p?.role) { MemberRole.admin => 'Yönetici', _ => 'Üye' };
    return Scaffold(
      appBar: AppBar(title: const Text('Davetle katıl')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(kSide), children: [
          TextField(
            controller: _code,
            autofocus: p == null,
            textCapitalization: TextCapitalization.characters,
            style: const TextStyle(fontFamily: mono, fontSize: 22, letterSpacing: 3, fontWeight: FontWeight.w700),
            decoration: const InputDecoration(labelText: 'Davet kodu', hintText: 'ABCD23EFGH'),
            onChanged: (_) => setState(() => _preview = null),
            onSubmitted: (_) => signedOut ? null : _check(),
          ),
          if (signedOut) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              maxLength: 60,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Adın', helperText: 'Ailen seni bu adla görecek.', counterText: ''),
              onSubmitted: (_) => _check(),
            ),
          ],
          const SizedBox(height: 16),
          if (p == null)
            BusyButton(label: signedOut ? 'Devam' : 'Daveti kontrol et', onPressed: _check)
          else ...[
            BandCard(
              band: Band.burgundy,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('DAVET', style: TextStyle(fontFamily: mono, fontWeight: FontWeight.w700, letterSpacing: 1.4, fontSize: 12, color: Brand.gold)),
                const SizedBox(height: 8),
                Text(p.householdName, style: const TextStyle(fontFamily: 'InterTight', fontWeight: FontWeight.w900, fontSize: 24)),
                const SizedBox(height: 6),
                Text('${p.memberCount} üye · Rolün: $role'),
              ]),
            ),
            const SizedBox(height: 16),
            if (p.alreadyMember)
              FilledButton(onPressed: _accept, child: const Text('Zaten üyesin · Yuvaya git'))
            else
              BusyButton(label: '${p.householdName} yuvasına katıl', onPressed: _accept),
            const SizedBox(height: 8),
            Text('Katıldığında bu yuvanın ortak rehberlerini ve işlerini görebilirsin. Diğer üyelerin "Sadece ben" içeriklerine erişemezsin.',
                style: context.t.bodySmall),
          ],
          if (signedOut) ...[const SizedBox(height: 16), const LegalNotice()],
        ]),
      ),
    );
  }
}
