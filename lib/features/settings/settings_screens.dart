import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/config.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/errors.dart';
import '../../core/turkish.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../services/notifications.dart';
import '../../services/purchases.dart';
import '../ads/ads.dart';
import '../auth/account.dart';
import 'legal_texts.dart';

final _profileProvider = FutureProvider.autoDispose<Profile>((ref) => ref.watch(repoProvider).myProfile());

/// Kullanıcı vazgeçerse false döner.
Future<bool> signOut(BuildContext context, WidgetRef ref) async {
  if (ref.read(accountProvider)?.guest ?? false) {
    final ok = await confirm(context, 'Yuvan kaybolacak',
        'Hesabını kaydetmedin. Çıkarsan bu yuvaya bir daha giremezsin. Önce "Yuvanı kaydet"e dokunabilirsin. Verilerini sunucudan da silmek istersen "Hesabı sil"i kullan.', ok: 'Yine de çık', destructive: true);
    if (!ok || !context.mounted) return false;
  }
  final pending = ref.read(pendingOpsProvider).value ?? const [];
  if (pending.isNotEmpty) {
    final ok = await confirm(context, 'Gönderilmemiş değişiklikler var',
        '${pending.length} işlem henüz sunucuya gönderilmedi. Çıkış yaparsan bu cihazdaki bekleyen değişiklikler silinir.', ok: 'Yine de çıkış yap', destructive: true);
    if (!ok) return false;
  }
  if (ref.read(appModeProvider) == AppMode.demo) {
    ref.read(demoModeProvider.notifier).set(false);
    return true;
  }
  await NotificationService.instance.clearAll();
  await ref.read(localStoreProvider).purgeAll();
  await ref.read(activeHouseholdIdProvider.notifier).select(null);
  await purchaseService.logOut().catchError((_) {});
  await Supabase.instance.client.auth.signOut();
  return true;
}

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final demo = ref.watch(appModeProvider) == AppMode.demo;
    final account = ref.watch(accountProvider);
    final profile = ref.watch(_profileProvider);
    final h = ref.watch(activeHouseholdProvider).value;
    final theme = ref.watch(themeModeProvider);
    final pending = ref.watch(pendingOpsProvider).value ?? const [];

    Widget tile(IconData icon, String title, {String? sub, VoidCallback? onTap, Color? color}) => ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: kSide),
          leading: Icon(icon, color: color),
          title: Text(title, style: color == null ? null : TextStyle(color: color)),
          subtitle: sub == null ? null : Text(sub),
          trailing: onTap == null ? null : const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Profil ve ayarlar')),
      body: ListView(padding: const EdgeInsets.only(bottom: 40), children: [
        const SectionLabel('Profil'),
        tile(Icons.person_outline_rounded, profile.value?.displayName ?? '…', sub: demo ? 'Örnek yuva' : account?.email ?? 'Hesap kaydedilmedi', onTap: demo ? null : () => _editName(context, ref, profile.value?.displayName ?? '')),
        if (ref.watch(unsavedAccountProvider))
          tile(Icons.verified_user_outlined, 'Yuvanı kaydet', sub: 'Telefonun değişirse kaybolmasın', color: context.c.label, onTap: () => context.push('/settings/save-account')),
        if (h != null) ...[
          const SectionLabel('Yuva'),
          tile(Icons.cottage_outlined, h.name, sub: h.timezone, onTap: h.myRole == MemberRole.owner && !demo ? () => _renameHousehold(context, ref, h) : null),
          tile(Icons.people_outline_rounded, 'Üye yönetimi', onTap: () => context.go('/family')),
          tile(Icons.workspace_premium_outlined, 'Abonelik', sub: h.plan == 'family' ? 'EmuYuva Aile' : 'Ücretsiz', onTap: () => context.push('/settings/subscription')),
          tile(Icons.delete_outline_rounded, 'Çöp kutusu', sub: 'Silinen rehberler 30 gün saklanır', onTap: () => context.push('/settings/trash')),
          if (h.myRole == MemberRole.owner && !demo)
            tile(Icons.delete_forever_outlined, 'Yuvayı sil', color: context.c.danger, onTap: () => _deleteHousehold(context, ref, h)),
        ],
        const SectionLabel('Uygulama'),
        tile(Icons.notifications_none_rounded, 'Bildirimler', onTap: () => context.push('/settings/notifications')),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: kSide),
          leading: const Icon(Icons.dark_mode_outlined),
          title: const Text('Tema'),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('Sistem')),
                ButtonSegment(value: ThemeMode.light, label: Text('Açık')),
                ButtonSegment(value: ThemeMode.dark, label: Text('Koyu')),
              ],
              selected: {theme},
              onSelectionChanged: (s) => ref.read(themeModeProvider.notifier).set(s.first),
            ),
          ),
        ),
        if (!demo) tile(Icons.sync_rounded, 'Senkronizasyon', sub: pending.isEmpty ? 'Her şey gönderildi' : '${pending.length} bekleyen işlem', onTap: () => context.push('/settings/sync')),
        const SectionLabel('Verilerim'),
        if (!demo) tile(Icons.download_outlined, 'Verilerimi dışa aktar', sub: 'Erişebildiğin kayıtlar, okunabilir JSON (ZIP)', onTap: () => _export(context, ref)),
        tile(Icons.privacy_tip_outlined, 'Gizlilik metni', onTap: () => context.push('/legal/privacy')),
        if (ref.watch(adPrivacyOptionsProvider).value ?? false)
          tile(Icons.ads_click_rounded, 'Reklam gizlilik seçenekleri', onTap: () => ref.read(adsGatewayProvider)?.showPrivacyOptions()),
        tile(Icons.description_outlined, 'Kullanım koşulları', onTap: () => context.push('/legal/terms')),
        tile(Icons.support_agent_outlined, 'Destek', sub: AppConfig.supportEmail.isEmpty ? 'Destek adresi yayın öncesi eklenecek' : AppConfig.supportEmail,
            onTap: AppConfig.supportEmail.isEmpty ? null : () => launchUrl(Uri(scheme: 'mailto', path: AppConfig.supportEmail, query: 'subject=EmuYuva destek'))),
        const SectionLabel('Hesap'),
        tile(Icons.logout_rounded, demo ? 'Örnek yuvadan çık' : 'Oturumu kapat', onTap: () async {
          final out = await signOut(context, ref);
          if (out && context.mounted) context.go('/welcome');
        }),
        if (!demo) tile(Icons.person_remove_outlined, 'Hesabı sil', color: context.c.danger, onTap: () => context.push('/settings/delete-account')),
      ]),
    );
  }

  Future<void> _editName(BuildContext context, WidgetRef ref, String current) async {
    final c = TextEditingController(text: current);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Adın'),
        content: TextField(controller: c, autofocus: true, maxLength: 60),
        actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Vazgeç')), TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Kaydet'))],
      ),
    );
    if (ok != true || c.text.trim().isEmpty) return;
    try {
      await ref.read(repoProvider).updateProfile(displayName: c.text.trim());
      ref.invalidate(_profileProvider);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _renameHousehold(BuildContext context, WidgetRef ref, Household h) async {
    final c = TextEditingController(text: h.name);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Yuva adı'),
        content: TextField(controller: c, autofocus: true, maxLength: 60),
        actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Vazgeç')), TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Kaydet'))],
      ),
    );
    if (ok != true || c.text.trim().isEmpty) return;
    try {
      await ref.read(repoProvider).renameHousehold(h.id, c.text.trim());
      ref.invalidate(householdsProvider);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _deleteHousehold(BuildContext context, WidgetRef ref, Household h) async {
    final ok = await confirm(context, '${h.name} silinsin mi?',
        'Yuvadaki bütün rehberler, işler, ekler ve üyelikler kalıcı olarak silinir. Bu işlem geri alınamaz. Bağlı bir abonelik varsa mağazadan ayrıca iptal etmelisin.',
        ok: 'Yuvayı sil', destructive: true);
    if (!ok) return;
    try {
      await ref.read(repoProvider).deleteHousehold(h.id);
      await ref.read(activeHouseholdIdProvider.notifier).select(null);
      ref.invalidate(householdsProvider);
      if (context.mounted) context.go('/home');
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    showSnack(context, 'Dışa aktarma hazırlanıyor…');
    try {
      final data = await ref.read(repoProvider).exportData();
      final archive = Archive()
        ..addFile(ArchiveFile.string('emuyuva.json', const JsonEncoder.withIndent('  ').convert(data)))
        ..addFile(ArchiveFile.string('BENIOKU.txt', 'EmuYuva veri dışa aktarımı\n${trDate(DateTime.now())}\n\nYalnızca erişebildiğin kayıtlar dahildir. Ekli dosyalar bu pakette yer almaz; uygulamadan indirilebilir.\n'));
      final bytes = ZipEncoder().encode(archive);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/emuyuva_disa_aktarim.zip');
      await file.writeAsBytes(bytes);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'application/zip')]));
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }
}

class NotificationSettingsScreen extends ConsumerStatefulWidget {
  const NotificationSettingsScreen({super.key});
  @override
  ConsumerState<NotificationSettingsScreen> createState() => _NotificationSettingsState();
}

class _NotificationSettingsState extends ConsumerState<NotificationSettingsScreen> {
  Map<String, dynamic>? _prefs;

  @override
  void initState() {
    super.initState();
    ref.read(repoProvider).notificationPrefs().then((p) => mounted ? setState(() => _prefs = Map.of(p)) : null).catchError((e) {
      if (mounted) showError(context, e);
    });
  }

  Future<void> _set(String k, Object v) async {
    setState(() => _prefs![k] = v);
    try {
      await ref.read(repoProvider).saveNotificationPrefs({..._prefs!, 'timezone': ref.read(activeHouseholdProvider).value?.timezone ?? 'Europe/Istanbul'}..remove('user_id'));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _prefs;
    Widget sw(String k, String title, String sub) => SwitchListTile(contentPadding: const EdgeInsets.symmetric(horizontal: kSide), value: p![k] != false, title: Text(title), subtitle: Text(sub), onChanged: (v) => _set(k, v));
    Future<void> pickTime(String k) async {
      final cur = (p![k] as String? ?? '22:00').split(':');
      final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(cur[0]), minute: int.parse(cur[1])));
      if (t != null) await _set(k, '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Bildirimler')),
      body: p == null
          ? const LoadingView()
          : ListView(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, 8),
                child: Text('Kilit ekranında rehber içeriği gösterilmez. Bildirimlerin her zaman zamanında ulaşacağı, cihaz ve işletim sistemi ayarlarına bağlıdır.', style: context.t.bodySmall),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: () async {
                  final ok = await NotificationService.instance.requestPermission();
                  if (context.mounted) showSnack(context, ok ? 'Bildirim izni açık' : 'Bildirim izni kapalı; cihaz ayarlarından açabilirsin');
                },
                child: const Text('Bildirim iznini kontrol et'),
              ).paddingSide(),
              sw('task_reminders', 'İş hatırlatmaları', 'Bu cihazda, hatırlatma eklediğin işler için'),
              sw('assignments', 'Bana atanan işler', 'Biri sana yeni bir iş atadığında'),
              sw('handovers', 'Devredilen işler', 'Biri sana bir iş devrettiğinde'),
              const SectionLabel('Sessiz saatler'),
              ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: kSide), title: const Text('Başlangıç'), trailing: Text(p['quiet_start'] ?? '—'), onTap: () => pickTime('quiet_start')),
              ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: kSide), title: const Text('Bitiş'), trailing: Text(p['quiet_end'] ?? '—'), onTap: () => pickTime('quiet_end')),
            ]),
    );
  }
}

extension on Widget {
  Widget paddingSide() => Padding(padding: const EdgeInsets.symmetric(horizontal: kSide, vertical: 4), child: this);
}

class SubscriptionScreen extends ConsumerStatefulWidget {
  const SubscriptionScreen({super.key});
  @override
  ConsumerState<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends ConsumerState<SubscriptionScreen> {
  List<Package>? _packages;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final uid = ref.read(repoProvider).currentUserId;
    if (ref.read(repoProvider).isDemo || uid == null) return;
    try {
      final p = await purchaseService.packages(uid);
      if (mounted) setState(() => _packages = p);
    } catch (e) {
      if (mounted) setState(() => _error = AppError.from(e).code == 'purchases_not_configured' ? 'purchases_not_configured' : 'load');
    }
  }

  Future<void> _afterPurchase(String householdId) async {
    // Webhook birkaç saniye sürebilir; hakları sunucudan yeniden okuyup yuvaya bağlarız.
    for (var i = 0; i < 5; i++) {
      try {
        await ref.read(repoProvider).attachSubscription(householdId);
        break;
      } on AppError catch (e) {
        if (e.code != 'no_entitlement' || i == 4) rethrow;
        await Future<void>.delayed(const Duration(seconds: 2));
      }
    }
    refreshHousehold(ref, householdId);
    ref.invalidate(householdsProvider);
  }

  Package? _selected;

  Package? get _choice => _selected ?? _packages?.firstWhere((p) => p.packageType == PackageType.annual, orElse: () => _packages!.first);

  Future<void> _buy(String uid, String householdId) async {
    final p = _choice;
    if (p == null) return;
    try {
      final ok = await purchaseService.buy(uid, p);
      if (ok) {
        await _afterPurchase(householdId);
        if (mounted) showSnack(context, 'EmuYuva Aile bu yuvada etkin');
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = ref.watch(activeHouseholdProvider).value;
    final uid = ref.watch(repoProvider).currentUserId;
    final demo = ref.watch(repoProvider).isDemo;
    if (h == null) return const Scaffold(body: LoadingView());
    final plan = ref.watch(planProvider(h.id));
    final isFamily = plan.value?.isFamily ?? h.plan == 'family';
    const soft = Color(0xCCF6E7C9);

    Widget storeArea() {
      if (demo) return const _Note('Örnek yuvada satın alma yapılamaz. Kendi yuvanı oluşturunca EmuYuva Aile\'ye geçebilirsin.');
      if (_error == 'purchases_not_configured') return const _Note('Satın alma bu derlemede henüz etkin değil. Mağaza sürümünde buradan abone olabilirsin.');
      if (_error != null) {
        return StateView.error(const AppError('unknown'), onRetry: () {
          setState(() => _error = null);
          _load();
        });
      }
      if (_packages == null) return const SizedBox(height: 120, child: LoadingView());
      if (_packages!.isEmpty) return const _Note('Mağazada şu an gösterilecek paket bulunamadı.');
      final monthly = _packages!.where((p) => p.packageType == PackageType.monthly).firstOrNull;
      return Column(children: [
        for (final p in _packages!)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _PackageCard(
              package: p,
              monthly: monthly,
              selected: identical(p, _choice),
              onTap: () => setState(() => _selected = p),
            ),
          ),
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          child: Theme(
            data: Theme.of(context).copyWith(
              filledButtonTheme: FilledButtonThemeData(
                style: FilledButton.styleFrom(backgroundColor: Brand.gold, foregroundColor: Brand.burgundyDeep, minimumSize: const Size.fromHeight(54)),
              ),
            ),
            child: BusyButton(label: 'EmuYuva Aile\'ye geç', onPressed: () => _buy(uid!, h.id)),
          ),
        ),
        const SizedBox(height: 8),
        const Text('İstediğin zaman iptal edebilirsin.', style: TextStyle(color: soft, fontSize: 13)),
      ]);
    }

    return Scaffold(
      backgroundColor: Brand.burgundyDeep,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Brand.cream,
        elevation: 0,
        title: const Text('Abonelik', style: TextStyle(color: Brand.cream)),
      ),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(center: Alignment(0, -0.85), radius: 1.1, colors: [Color(0xFF7A1636), Brand.burgundy, Brand.burgundyDeep], stops: [0, 0.45, 1]),
        ),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: Brand.cream),
          child: ListView(padding: const EdgeInsets.fromLTRB(kSide, 8, kSide, 40), children: [
            Center(
              child: Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFE08A), Brand.gold, Brand.goldDeep]),
                  boxShadow: [BoxShadow(color: Brand.gold.withValues(alpha: 0.35), blurRadius: 28, spreadRadius: 2)],
                ),
                child: const Icon(Icons.home_rounded, size: 50, color: Brand.burgundyDeep),
              ),
            ),
            const SizedBox(height: 18),
            const Text('EMUYUVA AİLE',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: mono, fontWeight: FontWeight.w700, letterSpacing: 2, fontSize: 13, color: Brand.gold)),
            const SizedBox(height: 6),
            Text(isFamily ? 'Yuvan tam güçte' : 'Bütün aile için\ndaha geniş bir yuva',
                textAlign: TextAlign.center,
                style: const TextStyle(fontFamily: 'InterTight', fontWeight: FontWeight.w900, fontSize: 28, height: 1.15, color: Brand.cream)),
            const SizedBox(height: 8),
            Text(isFamily ? 'EmuYuva Aile bu yuvada etkin. Teşekkürler!' : 'Tek abonelik, yuvadaki herkese yeter.',
                textAlign: TextAlign.center, style: const TextStyle(color: soft, fontSize: 15)),
            const SizedBox(height: 24),
            _GlassCard(
              child: Column(children: const [
                _Benefit(Icons.block_rounded, 'Reklamsız', 'Yuvadaki herkes için'),
                _Benefit(Icons.mic_rounded, 'Ayda 60 dk sesle anlatma', 'Ücretsizde 15 dk'),
                _Benefit(Icons.auto_awesome_rounded, 'Ayda 100 yapay zekâ düzenleme', 'Ücretsizde 30'),
                _Benefit(Icons.menu_book_rounded, '500 aktif rehber', 'Ücretsizde 100'),
                _Benefit(Icons.history_rounded, 'Her rehberin son 100 sürümü', 'Ücretsizde 5', last: true),
              ]),
            ),
            const SizedBox(height: 14),
            AsyncBody(
              value: plan,
              builder: (p) => _GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.isFamily ? 'Bu ayki kullanım · Aile' : 'Bu ayki kullanım · Ücretsiz plan',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.cream)),
                  const SizedBox(height: 12),
                  _Usage('Üye', p.memberCount, p.maxMembers),
                  _Usage('Aktif rehber', p.activeGuides, p.maxGuides),
                  _Usage('Yapay zekâ', p.usedAi, p.aiOps),
                  _Usage('Sesle anlatma (dk)', (p.usedSeconds / 60).ceil(), (p.transcriptionSeconds / 60).round()),
                  if (!p.isFamily && (p.activeGuides >= p.maxGuides || p.memberCount >= p.maxMembers))
                    const Text('Mevcut içeriğine erişimin ve dışa aktarma devam eder; yeni içerik veya üye eklemek için sınır aşılamaz.',
                        style: TextStyle(color: soft, fontSize: 12.5)),
                ]),
              ),
            ),
            const SizedBox(height: 22),
            if (!isFamily) storeArea(),
            if (!demo && _error == null) ...[
              const SizedBox(height: 18),
              Wrap(alignment: WrapAlignment.center, children: [
                _Link('Satın alımları geri yükle', () async {
                  try {
                    final ok = await purchaseService.restore(uid!);
                    if (ok) await _afterPurchase(h.id);
                    if (context.mounted) showSnack(context, ok ? 'Aboneliğin geri yüklendi' : 'Geri yüklenecek aktif abonelik bulunamadı');
                  } catch (e) {
                    if (context.mounted) showError(context, e);
                  }
                }),
                _Link('Durumu yenile', () async {
                  try {
                    await purchaseService.refresh(uid!);
                    refreshHousehold(ref, h.id);
                  } catch (e) {
                    if (context.mounted) showError(context, e);
                  }
                }),
                _Link('Aboneliği mağazada yönet', () async {
                  try {
                    final url = await purchaseService.managementUrl(uid!);
                    final fallback = Platform.isIOS ? 'https://apps.apple.com/account/subscriptions' : 'https://play.google.com/store/account/subscriptions';
                    await launchUrl(Uri.parse(url ?? fallback), mode: LaunchMode.externalApplication);
                  } catch (e) {
                    if (context.mounted) showError(context, e);
                  }
                }),
              ]),
            ],
            const SizedBox(height: 10),
            const Text(
                'Abonelik, satın aldığın kişi olarak bağladığın tek yuvaya fayda sağlar. Mağaza hesabın üzerinden yönetilir ve iptal edilene kadar otomatik yenilenir. Yenileme, dönem bitmeden en az 24 saat önce iptal edilmezse aynı ücretle gerçekleşir. İptal ettiğinde dönem sonuna kadar haklar sürer; verilerin silinmez.',
                textAlign: TextAlign.center,
                style: TextStyle(color: soft, fontSize: 11.5, height: 1.45)),
            Wrap(alignment: WrapAlignment.center, children: [
              _Link('Kullanım koşulları', () => context.push('/legal/terms')),
              _Link('Gizlilik', () => context.push('/legal/privacy')),
              _Link('Apple standart EULA', () => launchUrl(Uri.parse(AppConfig.appleEula))),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _GlassCard extends StatelessWidget {
  const _GlassCard({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        ),
        child: child,
      );
}

class _Benefit extends StatelessWidget {
  const _Benefit(this.icon, this.title, this.sub, {this.last = false});
  final IconData icon;
  final String title, sub;
  final bool last;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: last ? 0 : 14),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: Brand.gold.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: Brand.gold, size: 21),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: Brand.cream)),
              Text(sub, style: const TextStyle(fontSize: 12.5, color: Color(0x99F6E7C9))),
            ]),
          ),
          const Icon(Icons.check_rounded, color: Brand.gold, size: 20),
        ]),
      );
}

class _Usage extends StatelessWidget {
  const _Usage(this.label, this.used, this.max);
  final String label;
  final int used, max;
  @override
  Widget build(BuildContext context) {
    final v = max == 0 ? 0.0 : (used / max).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13.5, color: Color(0xCCF6E7C9)))),
          Text('$used / $max', style: const TextStyle(fontFamily: mono, fontSize: 12.5, color: Brand.cream)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: v,
            minHeight: 6,
            backgroundColor: Colors.white.withValues(alpha: 0.10),
            color: v >= 1 ? const Color(0xFFE79AB0) : Brand.gold,
          ),
        ),
      ]),
    );
  }
}

class _PackageCard extends StatelessWidget {
  const _PackageCard({required this.package, required this.monthly, required this.selected, required this.onTap});
  final Package package;
  final Package? monthly;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final annual = package.packageType == PackageType.annual;
    final product = package.storeProduct;
    String? save;
    if (annual && monthly != null && monthly!.storeProduct.price > 0) {
      final pct = (100 - product.price / (monthly!.storeProduct.price * 12) * 100).round();
      if (pct > 0) save = '%$pct tasarruf';
    }
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          decoration: BoxDecoration(
            color: selected ? Brand.gold.withValues(alpha: 0.12) : Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? Brand.gold : Colors.white24, width: selected ? 2 : 1.2),
          ),
          child: Row(children: [
            Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: selected ? Brand.gold : Colors.white54),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(annual ? 'Yıllık' : 'Aylık', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Brand.cream)),
                  if (annual)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: Brand.gold, borderRadius: BorderRadius.circular(20)),
                      child: Text(save ?? 'En avantajlı', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Brand.burgundyDeep)),
                    ),
                ]),
                if (annual && product.pricePerMonthString != null)
                  Text('Aylık ${product.pricePerMonthString}', style: const TextStyle(fontSize: 12.5, color: Color(0x99F6E7C9))),
              ]),
            ),
            // Fiyat mağazadan gelir; uygulamada sabit fiyat yoktur.
            Text('${product.priceString}${annual ? '/yıl' : '/ay'}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Brand.cream)),
          ]),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => _GlassCard(child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xCCF6E7C9))));
}

class _Link extends StatelessWidget {
  const _Link(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) =>
      TextButton(onPressed: onTap, style: TextButton.styleFrom(foregroundColor: const Color(0xCCF6E7C9), textStyle: const TextStyle(fontSize: 13)), child: Text(label));
}

class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});
  @override
  ConsumerState<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  List<({String id, String name, int members})>? _owned;
  final Set<String> _deleteChoice = {};
  bool _understood = false;

  @override
  void initState() {
    super.initState();
    ref.read(repoProvider).deletionBlockers().then((v) => mounted ? setState(() => _owned = v) : null).catchError((e) {
      if (mounted) showError(context, e);
    });
  }

  @override
  Widget build(BuildContext context) {
    final owned = _owned;
    final blocked = owned?.where((o) => !_deleteChoice.contains(o.id)).toList() ?? const [];
    return Scaffold(
      appBar: AppBar(title: const Text('Hesabı sil')),
      body: owned == null
          ? const LoadingView()
          : ListView(padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, 40), children: [
              Text('Hesabını silersen:', style: context.t.titleMedium),
              const SizedBox(height: 8),
              const Text(
                '• Hesabın ve profilin kalıcı olarak silinir.\n'
                '• "Sadece ben" ve seçili kişilerle paylaştığın rehberler silinir.\n'
                '• Yuvayla paylaştığın rehberler yuvada kalır; oluşturan kişi "eski üye" görünür.\n'
                '• Sana atanmış açık işler sorumlusuz kalır.\n'
                '• Ses kayıtların silinir.',
                style: TextStyle(height: 1.6),
              ),
              const SizedBox(height: 12),
              Panel(child: Text('Önemli: Hesap silme, App Store veya Google Play aboneliğini otomatik olarak iptal ETMEZ. Aktif bir aboneliğin varsa önce mağaza üzerinden iptal et.', style: context.t.bodyMedium)),
              if (owned.isNotEmpty) ...[
                const SectionLabelPadless('Sahibi olduğun yuvalar'),
                Text('Her biri için ya sahipliği başka bir üyeye devret (Ailem ekranından) ya da yuvayı silmeyi seç.', style: context.t.bodySmall),
                for (final o in owned)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _deleteChoice.contains(o.id),
                    onChanged: (v) => setState(() => v! ? _deleteChoice.add(o.id) : _deleteChoice.remove(o.id)),
                    title: Text('${o.name} yuvasını sil'),
                    subtitle: Text('${o.members} üye · tüm içerik silinir'),
                  ),
              ],
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _understood,
                onChanged: (v) => setState(() => _understood = v!),
                title: const Text('Sonuçları anladım; bu işlem geri alınamaz.'),
              ),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: context.c.danger, foregroundColor: Colors.white),
                onPressed: !_understood || blocked.isNotEmpty
                    ? null
                    : () async {
                        try {
                          await ref.read(repoProvider).deleteAccount(deleteHouseholds: _deleteChoice.toList());
                          await NotificationService.instance.clearAll();
                          if (context.mounted) context.go('/welcome');
                        } catch (e) {
                          if (context.mounted) showError(context, e);
                        }
                      },
                child: const Text('Hesabımı kalıcı olarak sil'),
              ),
              if (blocked.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Önce sahibi olduğun yuvalar için bir seçim yap.', style: context.t.bodySmall)),
            ]),
    );
  }
}

class SectionLabelPadless extends StatelessWidget {
  const SectionLabelPadless(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(top: 20, bottom: 6), child: Text(trUpper(text), style: context.t.labelMedium));
}

class SyncStatusScreen extends ConsumerWidget {
  const SyncStatusScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ops = ref.watch(pendingOpsProvider).value ?? const [];
    final store = ref.watch(localStoreProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Senkronizasyon')),
      body: ops.isEmpty
          ? const StateView(icon: Icons.cloud_done_outlined, title: 'Her şey gönderildi', body: 'Bekleyen ya da başarısız işlem yok.')
          : ListView(children: [
              for (final o in ops)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: kSide),
                  leading: Icon(o.status == 'pending' ? Icons.schedule_rounded : Icons.error_outline_rounded, color: o.status == 'pending' ? null : context.c.danger),
                  title: Text(switch (o.kind) { 'complete_task' => 'İş tamamlama', 'save_guide' => 'Rehber kaydı', _ => o.kind }),
                  subtitle: Text(switch (o.status) {
                    'pending' => 'Bağlantı gelince gönderilecek · ${trRelative(o.createdAt, DateTime.now())}',
                    'conflict' => 'Bu rehber başka biri tarafından değiştirildi. Rehberi açıp yeniden düzenle; kopyan silinmedi.',
                    _ => AppError(o.error ?? 'unknown').message,
                  }),
                  trailing: o.status == 'pending'
                      ? null
                      : IconButton(
                          tooltip: 'Kaldır',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () async {
                            if (await confirm(context, 'İşlem kaldırılsın mı?', 'Bu değişiklik sunucuya gönderilmeyecek.', ok: 'Kaldır', destructive: true)) await store.removeOp(o.id);
                          },
                        ),
                ),
            ]),
    );
  }
}

class TrashScreen extends ConsumerWidget {
  const TrashScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final h = ref.watch(activeHouseholdProvider).value;
    if (h == null) return const Scaffold(body: LoadingView());
    final trash = ref.watch(trashGuidesProvider(h.id));
    return Scaffold(
      appBar: AppBar(title: const Text('Çöp kutusu')),
      body: AsyncBody(
        value: trash,
        builder: (list) => list.isEmpty
            ? const StateView(icon: Icons.delete_outline_rounded, title: 'Çöp kutusu boş')
            : ListView(children: [
                for (final g in list)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: kSide),
                    title: Text(g.title),
                    subtitle: const Text('30 gün sonra kalıcı olarak silinir'),
                    trailing: TextButton(
                      onPressed: () async {
                        try {
                          await ref.read(repoProvider).setGuideFlags(g.id, deleted: false);
                          refreshHousehold(ref, h.id);
                        } catch (e) {
                          if (context.mounted) showError(context, e);
                        }
                      },
                      child: const Text('Geri yükle'),
                    ),
                  ),
              ]),
      ),
    );
  }
}

class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.doc});
  final String doc;
  @override
  Widget build(BuildContext context) {
    final privacy = doc == 'privacy';
    final url = privacy ? AppConfig.privacyUrl : AppConfig.termsUrl;
    return Scaffold(
      appBar: AppBar(title: Text(privacy ? 'Gizlilik metni' : 'Kullanım koşulları')),
      body: ListView(padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, 40), children: [
        Panel(child: Text('Taslak metindir. Yayın öncesi veri sorumlusu bilgileri ve iletişim adresi eklenmeli, hukuki inceleme yapılmalıdır.', style: context.t.bodySmall)),
        const SizedBox(height: 16),
        Text(privacy ? privacyDraft : termsDraft, style: context.t.bodyMedium),
        if (url.isNotEmpty) TextButton(onPressed: () => launchUrl(Uri.parse(url)), child: const Text('Güncel metni web\'de aç')),
      ]),
    );
  }
}

class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: StateView(icon: Icons.explore_off_outlined, title: 'Sayfa bulunamadı', body: 'Bu içerik silinmiş ya da erişimin kaldırılmış olabilir.', actionLabel: 'Yuvam\'a dön', action: () => context.go('/home')),
      );
}
