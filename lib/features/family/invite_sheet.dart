import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';

/// Davet oluşturma: rol, kullanım sınırı, süre. Kod yalnız bir kez gösterilir.
Future<void> showInviteSheet(BuildContext context, WidgetRef ref, String householdId, {MemberRole myRole = MemberRole.owner}) =>
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (_) => _InviteSheet(householdId: householdId, myRole: myRole),
    );

class _InviteSheet extends ConsumerStatefulWidget {
  const _InviteSheet({required this.householdId, required this.myRole});
  final String householdId;
  final MemberRole myRole;
  @override
  ConsumerState<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends ConsumerState<_InviteSheet> {
  MemberRole _role = MemberRole.member;
  int _uses = 1;
  int _days = 7;
  String? _code;

  Future<void> _create() async {
    try {
      final code = await ref.read(repoProvider).createInvite(widget.householdId, _role, _uses, _days);
      setState(() => _code = code);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pretty = _code == null ? '' : '${_code!.substring(0, 5)} ${_code!.substring(5)}';
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, kSide),
          child: _code == null
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Aileni davet et', style: context.t.headlineSmall),
                  const SizedBox(height: 6),
                  Text('Bir kod oluştur ve gönder. Kod $_days gün geçerli, $_uses kişi kullanabilir.', style: context.t.bodyMedium?.copyWith(color: context.c.muted)),
                  const SizedBox(height: 20),
                  BusyButton(label: 'Davet kodunu oluştur', onPressed: _create),
                  const SizedBox(height: 8),
                  MoreOptions(title: 'Seçenekler', children: [
                    if (widget.myRole == MemberRole.owner) ...[
                      Text('Rol', style: context.t.titleSmall),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, children: [
                        ChoiceChip(label: const Text('Üye'), selected: _role == MemberRole.member, onSelected: (_) => setState(() => _role = MemberRole.member)),
                        ChoiceChip(label: const Text('Yönetici'), selected: _role == MemberRole.admin, onSelected: (_) => setState(() => _role = MemberRole.admin)),
                      ]),
                      const SizedBox(height: 16),
                    ],
                    Text('Kaç kişi kullanabilir?', style: context.t.titleSmall),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, children: [
                      for (final n in [1, 3, 5]) ChoiceChip(label: Text('$n kişi'), selected: _uses == n, onSelected: (_) => setState(() => _uses = n)),
                    ]),
                    const SizedBox(height: 16),
                    Text('Geçerlilik', style: context.t.titleSmall),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, children: [
                      for (final d in [1, 7, 30]) ChoiceChip(label: Text('$d gün'), selected: _days == d, onSelected: (_) => setState(() => _days = d)),
                    ]),
                  ]),
                ])
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Davet kodun', style: context.t.headlineSmall),
                  const SizedBox(height: 6),
                  Text('Bu kodu yalnızca şimdi görebilirsin. Güvendiğin kişiyle paylaş.', style: context.t.bodySmall),
                  const SizedBox(height: 18),
                  BandCard(
                    band: Band.gold,
                    child: Center(
                      child: SelectableText(pretty, semanticsLabel: _code!.split('').join(' '),
                          style: const TextStyle(fontFamily: mono, fontWeight: FontWeight.w700, fontSize: 30, letterSpacing: 3, color: Brand.burgundyDeep)),
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    icon: const Icon(Icons.ios_share_rounded),
                    label: const Text('Paylaş'),
                    onPressed: () => SharePlus.instance.share(ShareParams(text: 'EmuYuva\'da yuvamıza katıl!\nUygulama yüklüyse bu bağlantıya dokun: emuyuva://app/join?code=$_code\nYa da uygulamada "Davetle katıl"a dokunup kodu gir: $_code\nKod $_days gün geçerli.')),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('Kopyala'),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _code!));
                      showSnack(context, 'Kod kopyalandı');
                    },
                  ),
                ]),
        ),
      ),
    );
  }
}
