import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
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
import 'house_color_sheet.dart';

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
  await ref.read(clearDeviceDataProvider)();
  await Supabase.instance.client.auth.signOut();
  return true;
}

/// Ayar satırlarını tek kartta toplar, aralarına ince çizgi koyar.
class _Group extends StatelessWidget {
  const _Group(this.tiles);
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: kSide),
        child: Panel(
          padding: EdgeInsets.zero,
          child: Column(children: [for (final (i, t) in tiles.indexed) ...[if (i > 0) const Divider(height: 1), t]]),
        ),
      );
}

/// Ayarların en üstündeki aile planı kartı.
class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.family});
  final bool family;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(kSide, 8, kSide, 0),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(gradient: planGradient, borderRadius: BorderRadius.circular(24)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Icon(Icons.workspace_premium_rounded, size: 30, color: Brand.burgundyDeep),
              const SizedBox(width: 10),
              Expanded(child: Text('EmuYuva Aile', style: context.t.headlineSmall?.copyWith(color: Brand.burgundyDeep))),
            ]),
            const SizedBox(height: 8),
            Text(
              family ? 'Aile planın etkin. Bütün yuva yararlanıyor.' : 'Bütün aile için reklamsız kullanım, aylık özet, yuvana özel renk${Platform.isIOS ? ' ve ana ekran widget\'ı' : ''}.',
              style: const TextStyle(color: Brand.burgundyDeep, fontWeight: FontWeight.w600, fontSize: 15, height: 1.4),
            ),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Brand.burgundy, foregroundColor: Brand.cream),
              onPressed: () => context.push('/settings/subscription'),
              child: Text(family ? 'Planı gör' : 'Planı incele'),
            ),
          ]),
        ),
      );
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
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          leading: Icon(icon, color: color ?? context.c.label),
          title: Text(title, style: color == null ? null : TextStyle(color: color)),
          subtitle: sub == null ? null : Text(sub),
          trailing: onTap == null ? null : const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Profil ve ayarlar')),
      body: ListView(padding: const EdgeInsets.only(bottom: 40), children: [
        if (h != null) _PlanCard(family: h.plan == 'family'),
        const SectionLabel('Profil'),
        _Group([
          tile(Icons.person_outline_rounded, profile.value?.displayName ?? '…', sub: demo ? 'Örnek yuva' : account == null || account.guest ? 'Hesap kaydedilmedi' : account.email ?? 'Apple ile kaydedildi', onTap: demo ? null : () => _editName(context, ref, profile.value?.displayName ?? '')),
          if (ref.watch(unsavedAccountProvider))
            tile(Icons.verified_user_outlined, 'Yuvanı kaydet', sub: 'Telefonun değişirse kaybolmasın', color: context.c.label, onTap: () => context.push('/settings/save-account')),
        ]),
        if (h != null) ...[
          const SectionLabel('Yuva'),
          _Group([
            tile(Icons.cottage_outlined, h.name, sub: h.timezone, onTap: h.myRole == MemberRole.owner && !demo ? () => _renameHousehold(context, ref, h) : null),
            if (h.canManage)
              tile(Icons.palette_outlined, 'Yuva rengi', sub: familyFeatures(h, ref.watch(appModeProvider)) ? ref.watch(houseColorProvider).label : 'Aile planında', onTap: () => showHouseColorSheet(context)),
            tile(Icons.people_outline_rounded, 'Üye yönetimi', onTap: () => context.go('/family')),
            tile(Icons.delete_outline_rounded, 'Çöp kutusu', sub: 'Silinen rehberler 30 gün saklanır', onTap: () => context.push('/settings/trash')),
            if (h.myRole == MemberRole.owner && !demo)
              tile(Icons.delete_forever_outlined, 'Yuvayı sil', color: context.c.danger, onTap: () => _deleteHousehold(context, ref, h)),
          ]),
        ],
        const SectionLabel('Uygulama'),
        _Group([
          tile(Icons.notifications_none_rounded, 'Bildirimler', onTap: () => context.push('/settings/notifications')),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            leading: const Icon(Icons.dark_mode_outlined),
            title: const Text('Tema'),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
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
        ]),
        const SectionLabel('Verilerim ve destek'),
        _Group([
          if (!demo) tile(Icons.download_outlined, 'Verilerimi dışa aktar', sub: 'Erişebildiğin kayıtlar, okunabilir JSON (ZIP)', onTap: () => _export(context, ref)),
          tile(Icons.privacy_tip_outlined, 'Gizlilik metni', onTap: () => context.push('/legal/privacy')),
          if (ref.watch(adPrivacyOptionsProvider).value ?? false)
            tile(Icons.ads_click_rounded, 'Reklam gizlilik seçenekleri', onTap: () => ref.read(adsGatewayProvider)?.showPrivacyOptions()),
          tile(Icons.description_outlined, 'Kullanım koşulları', onTap: () => context.push('/legal/terms')),
          tile(Icons.support_agent_outlined, 'Destek', sub: AppConfig.supportEmail.isEmpty ? 'Destek adresi yayın öncesi eklenecek' : AppConfig.supportEmail,
              onTap: AppConfig.supportEmail.isEmpty ? null : () => launchUrl(Uri(scheme: 'mailto', path: AppConfig.supportEmail, query: 'subject=EmuYuva destek'))),
        ]),
        const SectionLabel('Hesap'),
        _Group([
          tile(Icons.logout_rounded, demo ? 'Örnek yuvadan çık' : 'Oturumu kapat', onTap: () async {
            final out = await signOut(context, ref);
            if (out && context.mounted) context.go('/welcome');
          }),
          if (!demo) tile(Icons.person_remove_outlined, 'Hesabı sil', color: context.c.danger, onTap: () => context.push('/settings/delete-account')),
        ]),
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
      final p = await ref.read(purchaseServiceProvider).packages(uid);
      if (!mounted) return;
      setState(() {
        _packages = p;
        _cards?.dispose();
        _cards = PageController(viewportFraction: _PwCarousel.viewportFraction, initialPage: _index);
      });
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

  bool _yearly = true;
  PageController? _cards;

  @override
  void dispose() {
    _cards?.dispose();
    super.dispose();
  }

  /// Karttaki sıra seçiciyle aynı: önce aylık, sonra yıllık.
  List<Package> get _plans => [?_pkg(false), ?_pkg(true)];
  int get _index => _yearly ? (_plans.length - 1).clamp(0, 1) : 0;

  void _select(bool yearly) {
    setState(() => _yearly = yearly);
    final c = _cards;
    if (c == null || !c.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      c.jumpToPage(_index);
    } else {
      c.animateToPage(_index, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    }
  }

  Package? _pkg(bool yearly) =>
      _packages?.where((p) => p.packageType == (yearly ? PackageType.annual : PackageType.monthly)).firstOrNull;

  String _saving(bool yearly) {
    final m = _pkg(false)?.storeProduct.price ?? 0, y = _pkg(true)?.storeProduct.price ?? 0;
    if (yearly && m > 0) {
      final pct = (100 - y / (m * 12) * 100).round();
      if (pct > 0) return 'Aylığa göre %$pct tasarruf';
    }
    return 'İstediğin zaman iptal edebilirsin';
  }

  Future<void> _buy(String uid, String householdId) async {
    final p = _pkg(_yearly) ?? _pkg(!_yearly);
    if (p == null) return;
    try {
      final ok = await ref.read(purchaseServiceProvider).buy(uid, p);
      if (ok) {
        await _afterPurchase(householdId);
        if (mounted) showSnack(context, 'EmuYuva Aile bu yuvada etkin');
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _restore(String uid, String householdId) async {
    try {
      final ok = await ref.read(purchaseServiceProvider).restore(uid);
      if (ok) await _afterPurchase(householdId);
      if (mounted) showSnack(context, ok ? 'Aboneliğin geri yüklendi' : 'Geri yüklenecek aktif abonelik bulunamadı');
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
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    Widget cardArea() {
      if (isFamily) return const _PwNote('EmuYuva Aile bu yuvada etkin. Teşekkürler!');
      if (demo) return const _PwNote('Örnek yuvada satın alma yapılamaz. Kendi yuvanı oluşturunca EmuYuva Aile\'ye geçebilirsin.');
      if (_error == 'purchases_not_configured') return const _PwNote('Satın alma bu derlemede henüz etkin değil. Mağaza sürümünde buradan abone olabilirsin.');
      if (_error != null) {
        return StateView.error(const AppError('unknown'), onRetry: () {
          setState(() => _error = null);
          _load();
        });
      }
      if (_packages == null) return const SizedBox(height: 220, child: LoadingView());
      final plans = _plans;
      if (plans.isEmpty) return const _PwNote('Mağazada şu an gösterilecek paket bulunamadı.');
      return _PwCarousel(
        controller: _cards!,
        index: _index,
        count: plans.length,
        onChanged: (i) {
          final yearly = plans[i].packageType == PackageType.annual;
          if (yearly != _yearly) {
            HapticFeedback.selectionClick();
            setState(() => _yearly = yearly);
          }
        },
        cardBuilder: (i) {
          final product = plans[i].storeProduct;
          final yearly = plans[i].packageType == PackageType.annual;
          return _PwPlanCard(
            name: yearly ? 'YILLIK' : 'AYLIK',
            // Fiyat mağazadan gelir; uygulamada sabit fiyat yoktur.
            price: product.priceString,
            term: yearly ? '/ yıl' : '/ ay',
            perMonth: yearly ? product.pricePerMonthString : null,
            note: _saving(yearly),
            selected: i == _index,
            onTap: () => _select(yearly),
          );
        },
      );
    }

    final canBuy = !isFamily && !demo && _error == null && (_packages?.isNotEmpty ?? false);

    return Scaffold(
      backgroundColor: _Pw.base,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(center: Alignment(0, -1.08), radius: 1.3, stops: [0, 0.48, 1], colors: [_Pw.glowTop, _Pw.glowMid, _Pw.base]),
        ),
        child: SafeArea(
          bottom: false,
          child: CustomScrollView(slivers: [
            SliverToBoxAdapter(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 16, 0),
                  child: Row(children: [
                    // Büyük yazıda kapat düğmesini dışarı itmesin, sığacak kadar küçülsün.
                    const Expanded(child: Align(alignment: Alignment.centerLeft, child: FittedBox(fit: BoxFit.scaleDown, child: _PwBrand()))),
                    IconButton(
                      tooltip: 'Kapat',
                      onPressed: () => Navigator.maybePop(context),
                      style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.08), foregroundColor: Brand.cream),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ]),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(24, 24, 24, 0),
                  child: Text('Yuvadaki herkes için daha fazla alan, sıfır reklam.',
                      style: TextStyle(color: Brand.cream, fontSize: 24, fontWeight: FontWeight.w700, height: 1.28, letterSpacing: -0.4)),
                ),
                const SizedBox(height: 24),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: IntrinsicHeight(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _PwFeature(Icons.block_rounded, 'Reklamsız', 'Herkese', first: true),
                      _PwFeature(Icons.mic_rounded, 'Sesle anlatma', '60 dk/ay'),
                      _PwFeature(Icons.auto_awesome_rounded, 'Yapay zekâ', '100/ay'),
                      _PwFeature(Icons.menu_book_rounded, 'Aktif rehber', '500'),
                    ]),
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: IntrinsicHeight(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const _PwFeature(Icons.insights_rounded, 'Aylık özet', 'Kim ne yaptı', first: true),
                      const _PwFeature(Icons.palette_rounded, 'Yuva rengi', '6 renk'),
                      // Widget şimdilik yalnız iPhone'da var.
                      if (Platform.isIOS) const _PwFeature(Icons.widgets_rounded, 'Widget', 'Ana ekranda'),
                      const _PwFeature(Icons.cottage_rounded, 'Yuva sayısı', '3'),
                    ]),
                  ),
                ),
                const SizedBox(height: 22),
                if (!isFamily)
                  Center(child: _PwToggle(yearly: _yearly, onChanged: _select)),
                const SizedBox(height: 16),
              ]),
            ),
            SliverFillRemaining(
              hasScrollBody: false,
              child: Container(
                padding: EdgeInsets.fromLTRB(18, 0, 18, 12 + bottomInset),
                decoration: BoxDecoration(
                  color: _Pw.panel,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
                  border: const Border(top: BorderSide(color: _Pw.panelBorder)),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 30, offset: const Offset(0, -8))],
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _PwBestPrice(visible: canBuy && _yearly),
                  cardArea(),
                  const SizedBox(height: 18),
                  if (canBuy) ...[
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: _PwContinue(onPressed: () => _buy(uid!, h.id))),
                    const SizedBox(height: 6),
                  ],
                  if (!demo && _error == null)
                    Center(child: _PwLink('Satın alımları geri yükle', size: 14, weight: FontWeight.w600, color: _Pw.link, onTap: () => _restore(uid!, h.id))),
                  if (isFamily && !demo)
                    Center(
                      child: _PwLink('Aboneliği mağazada yönet', size: 14, weight: FontWeight.w600, color: _Pw.link, onTap: () async {
                        try {
                          final url = await ref.read(purchaseServiceProvider).managementUrl(uid!);
                          final fallback = Platform.isIOS ? 'https://apps.apple.com/account/subscriptions' : 'https://play.google.com/store/account/subscriptions';
                          await launchUrl(Uri.parse(url ?? fallback), mode: LaunchMode.externalApplication);
                        } catch (e) {
                          if (context.mounted) showError(context, e);
                        }
                      }),
                    ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Text(
                      '${Platform.isIOS ? 'Ödeme, satın alma onaylandığında Apple Kimliği hesabından alınır.' : 'Ödeme, satın alma onaylandığında Google Play hesabından alınır.'} Abonelik, dönem bitmeden en az 24 saat önce iptal edilmezse aynı ücretle otomatik yenilenir. Mağaza hesap ayarlarından yönetebilir ve iptal edebilirsin. Abonelik, bağladığın tek yuvaya fayda sağlar; iptal ettiğinde verilerin silinmez.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: _Pw.legal, fontSize: 11.5, height: 1.5),
                    ),
                  ),
                  Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    _PwLink('Kullanım koşulları', onTap: () => context.push('/legal/terms')),
                    const Text('|', style: TextStyle(color: _Pw.legal, fontSize: 12)),
                    _PwLink('Gizlilik', onTap: () => context.push('/legal/privacy')),
                    const Text('|', style: TextStyle(color: _Pw.legal, fontSize: 12)),
                    _PwLink('EULA', onTap: () => launchUrl(Uri.parse(AppConfig.appleEula))),
                  ]),
                  const SizedBox(height: 18),
                  AsyncBody(value: plan, builder: (p) => _PwUsage(plan: p)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// EmuFit mağaza ekranının düzeni, EmuYuva'nın bordo-altın renkleriyle.
abstract final class _Pw {
  static const base = Color(0xFF1C020B);
  static const glowTop = Color(0xFF7A1636);
  static const glowMid = Color(0xFF3A0619);
  static const panel = Color(0xFF14020A);
  static const panelBorder = Color(0x33F2B233);
  static const soft = Color(0xE0F6E7C9);
  static const legal = Color(0x80F6E7C9);
  static const link = Color(0xFFF2B233);
  static const smallLink = Color(0xB3F6E7C9);
}

class _PwBrand extends StatelessWidget {
  const _PwBrand();
  @override
  Widget build(BuildContext context) => Semantics(
        label: 'EmuYuva',
        excludeSemantics: true,
        child: const Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.home_rounded, color: Brand.gold, size: 26),
          SizedBox(width: 6),
          Text('EMU', style: TextStyle(color: Brand.cream, fontSize: 25, fontWeight: FontWeight.w900, letterSpacing: -0.5, height: 1)),
          Text('Yuva', style: TextStyle(color: Brand.gold, fontSize: 25, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, letterSpacing: -0.5, height: 1)),
        ]),
      );
}

class _PwFeature extends StatelessWidget {
  const _PwFeature(this.icon, this.label, this.limit, {this.first = false});
  final IconData icon;
  final String label, limit;
  final bool first;
  @override
  Widget build(BuildContext context) => Expanded(
        child: DecoratedBox(
          decoration: BoxDecoration(border: first ? null : const Border(left: BorderSide(color: Color(0x22F6E7C9)))),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Brand.gold.withValues(alpha: 0.12),
                  border: Border.all(color: Brand.gold.withValues(alpha: 0.32)),
                ),
                child: Icon(icon, color: Brand.gold, size: 22),
              ),
              const SizedBox(height: 9),
              Text(label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _Pw.soft, fontSize: 12, fontWeight: FontWeight.w600, height: 1.3)),
              const SizedBox(height: 3),
              Text(limit, textAlign: TextAlign.center, style: const TextStyle(color: Brand.cream, fontSize: 12, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      );
}

class _PwToggle extends StatelessWidget {
  const _PwToggle({required this.yearly, required this.onChanged});
  final bool yearly;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    Widget tab(String label, bool value) {
      final active = yearly == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: active,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(value),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: active ? Brand.gold : Colors.transparent, borderRadius: BorderRadius.circular(999)),
              child: Text(label,
                  style: TextStyle(color: active ? Brand.burgundyDeep : _Pw.soft, fontSize: 17, fontWeight: active ? FontWeight.w700 : FontWeight.w600)),
            ),
          ),
        ),
      );
    }

    return Container(
      width: 302,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Brand.gold.withValues(alpha: 0.28)),
      ),
      child: Row(children: [tab('Aylık', false), const SizedBox(width: 4), tab('Yıllık', true)]),
    );
  }
}

class _PwBestPrice extends StatelessWidget {
  const _PwBestPrice({required this.visible});
  final bool visible;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 42,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Flexible(
                child: Text('En iyi fiyat',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.fade,
                    style: TextStyle(fontFamily: 'Caveat', color: Brand.gold, fontSize: 22, fontWeight: FontWeight.w600, height: 1)),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 4, top: 8),
                child: Transform.rotate(angle: 0.21, child: const Icon(Icons.south_east_rounded, color: Brand.gold, size: 18)),
              ),
            ]),
          ),
        ),
      );
}

/// EmuFit'teki gibi: ortadaki kart seçili ve tam boy, yandaki küçük ve soluk.
class _PwCarousel extends StatelessWidget {
  const _PwCarousel({required this.controller, required this.index, required this.count, required this.onChanged, required this.cardBuilder});
  static const viewportFraction = 0.66;

  /// Figtree'de ₺ yok; işaret her telefonda aynı görünsün diye Inter Tight'tan alınır.
  static const priceFallback = ['InterTight'];
  final PageController controller;
  final int index, count;
  final ValueChanged<int> onChanged;
  final Widget Function(int index) cardBuilder;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.35);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Column(children: [
      SizedBox(
        height: 340 * textScale,
        child: PageView.builder(
          controller: controller,
          itemCount: count,
          clipBehavior: Clip.none,
          onPageChanged: onChanged,
          itemBuilder: (context, i) => AnimatedBuilder(
            animation: controller,
            builder: (context, child) {
              final page = controller.hasClients && controller.position.haveDimensions ? controller.page ?? index.toDouble() : index.toDouble();
              final delta = (i - page).clamp(-1.0, 1.0);
              final scale = 1 - 0.15 * delta.abs();
              return Opacity(
                opacity: 1 - 0.45 * delta.abs(),
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0012)
                    ..rotateY(reduceMotion ? 0 : -delta * 0.09)
                    ..scaleByDouble(scale, scale, 1, 1),
                  child: child,
                ),
              );
            },
            child: Padding(padding: const EdgeInsets.fromLTRB(6, 6, 6, 10), child: cardBuilder(i)),
          ),
        ),
      ),
      if (count > 1) ...[
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == index ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(color: i == index ? Brand.gold : Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999)),
            ),
        ]),
      ],
    ]);
  }
}

class _PwPlanCard extends StatelessWidget {
  const _PwPlanCard({required this.name, required this.price, required this.term, required this.perMonth, required this.note, required this.selected, required this.onTap});
  final String name, price, term, note;
  final String? perMonth;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = selected ? const Color(0xFF2C0414) : Brand.cream;
    final body = selected ? const Color(0xFF5A2A38) : _Pw.soft;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFFFF6E3) : const Color(0xFF2A0A17),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? Brand.gold : const Color(0xFF45202E), width: selected ? 1.5 : 1),
            boxShadow: selected
                ? [
                    BoxShadow(color: Brand.gold.withValues(alpha: 0.16), spreadRadius: 4),
                    BoxShadow(color: Brand.gold.withValues(alpha: 0.26), blurRadius: 30, offset: const Offset(0, 12)),
                  ]
                : null,
          ),
          // Büyük yazı boyutunda içerik taşmaz, karta sığacak kadar küçülür.
          child: LayoutBuilder(
            builder: (context, c) => FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: c.maxWidth,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: c.maxHeight),
                  child: IntrinsicHeight(
                    child: Column(children: [
                      Text(name, style: TextStyle(color: ink, fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.3, height: 1)),
                      Container(
                        width: 22,
                        height: 3,
                        margin: const EdgeInsets.fromLTRB(0, 9, 0, 11),
                        decoration: BoxDecoration(color: ink.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(2)),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(price, style: TextStyle(fontFamilyFallback: _PwCarousel.priceFallback, color: ink, fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -1, height: 1)),
                      ),
                      const SizedBox(height: 7),
                      Text(term, style: TextStyle(color: body, fontSize: 14, fontWeight: FontWeight.w600, height: 1)),
                      if (perMonth != null) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(color: selected ? Brand.gold : const Color(0xFF45202E), borderRadius: BorderRadius.circular(999)),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('$perMonth / ay', style: TextStyle(fontFamilyFallback: _PwCarousel.priceFallback, color: ink, fontSize: 13, fontWeight: FontWeight.w700, height: 1)),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      for (final f in const ['Herkes için reklamsız', 'Son 100 rehber sürümü', 'Bütün yuvaya tek abonelik'])
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(children: [
                            Icon(Icons.check_rounded, size: 15, color: selected ? Brand.goldDeep : body),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(f, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: body, fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.2)),
                            ),
                          ]),
                        ),
                      const Spacer(),
                      FractionallySizedBox(
                        widthFactor: 0.78,
                        child: Container(height: 1, margin: const EdgeInsets.fromLTRB(0, 14, 0, 11), color: ink.withValues(alpha: 0.16)),
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 34),
                        child: Text(note, textAlign: TextAlign.center, style: TextStyle(color: body, fontSize: 13, fontWeight: FontWeight.w500, height: 1.35)),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PwContinue extends StatelessWidget {
  const _PwContinue({required this.onPressed});
  final Future<void> Function() onPressed;
  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          boxShadow: [BoxShadow(color: Brand.gold.withValues(alpha: 0.22), blurRadius: 28, offset: const Offset(0, 8))],
        ),
        child: SizedBox(
          height: 60,
          width: double.infinity,
          child: Theme(
            data: Theme.of(context).copyWith(
              filledButtonTheme: FilledButtonThemeData(
                style: FilledButton.styleFrom(
                  backgroundColor: Brand.gold,
                  foregroundColor: Brand.burgundyDeep,
                  shape: const StadiumBorder(),
                  textStyle: const TextStyle(fontFamily: 'Figtree', fontSize: 21, fontWeight: FontWeight.w700),
                  minimumSize: const Size.fromHeight(60),
                ),
              ),
            ),
            child: BusyButton(label: 'Devam et', trailingIcon: Icons.arrow_forward_rounded, onPressed: onPressed),
          ),
        ),
      );
}

class _PwLink extends StatelessWidget {
  const _PwLink(this.text, {required this.onTap, this.size = 12, this.weight = FontWeight.w500, this.color = _Pw.smallLink});
  final String text;
  final VoidCallback onTap;
  final double size;
  final FontWeight weight;
  final Color color;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
          child: Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(color: color, fontSize: size, fontWeight: weight, decoration: TextDecoration.underline, decorationColor: color)),
        ),
      );
}

class _PwNote extends StatelessWidget {
  const _PwNote(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Brand.gold.withValues(alpha: 0.30)),
        ),
        child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: _Pw.soft, fontSize: 14.5, height: 1.4)),
      );
}

/// "Neler dahil" yerine: bu ayki kullanım ve ücretsiz plan sınırları.
class _PwUsage extends StatelessWidget {
  const _PwUsage({required this.plan});
  final PlanInfo plan;
  @override
  Widget build(BuildContext context) {
    Widget row(String label, int used, int max) {
      final v = max == 0 ? 0.0 : (used / max).clamp(0.0, 1.0);
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 13.5, color: _Pw.soft))),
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

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(plan.isFamily ? 'BU AY · AİLE' : 'BU AY · ÜCRETSİZ PLAN',
          style: const TextStyle(fontFamily: mono, fontWeight: FontWeight.w700, letterSpacing: 1.3, fontSize: 12, color: Brand.gold)),
      const SizedBox(height: 12),
      row('Üye', plan.memberCount, plan.maxMembers),
      row('Aktif rehber', plan.activeGuides, plan.maxGuides),
      row('Yapay zekâ işlemi', plan.usedAi, plan.aiOps),
      row('Sesle anlatma (dk)', (plan.usedSeconds / 60).ceil(), (plan.transcriptionSeconds / 60).round()),
      if (!plan.isFamily && (plan.activeGuides >= plan.maxGuides || plan.memberCount >= plan.maxMembers))
        const Text('Mevcut içeriğine erişimin ve dışa aktarma devam eder; yeni içerik veya üye eklemek için sınır aşılamaz.',
            style: TextStyle(color: _Pw.legal, fontSize: 12.5)),
    ]);
  }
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
              Panel(child: Text('Önemli: Hesap silme, ${Platform.isIOS ? 'App Store' : 'Google Play'} aboneliğini otomatik olarak iptal ETMEZ. Aktif bir aboneliğin varsa önce mağaza üzerinden iptal et.', style: context.t.bodyMedium)),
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
              // İşlem sürerken kapanır: ikinci dokunuş silinmiş hesapla istek atıp hata gösteriyordu.
              BusyButton(
                danger: true,
                label: 'Hesabımı kalıcı olarak sil',
                onPressed: !_understood || blocked.isNotEmpty
                    ? null
                    : () async {
                        final clear = ref.read(clearDeviceDataProvider);
                        try {
                          await ref.read(repoProvider).deleteAccount(deleteHouseholds: _deleteChoice.toList());
                          await clear();
                          if (context.mounted) context.go('/welcome');
                        } catch (e) {
                          if (context.mounted) showError(context, e);
                        }
                      },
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
