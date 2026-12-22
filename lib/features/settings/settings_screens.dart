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
          if (AppConfig.hasPurchases || h.plan == 'family') tile(Icons.workspace_premium_outlined, 'Abonelik', sub: h.plan == 'family' ? 'EmuYuva Aile' : 'Ücretsiz', onTap: () => context.push('/settings/subscription')),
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

  @override
  Widget build(BuildContext context) {
    final h = ref.watch(activeHouseholdProvider).value;
    final uid = ref.watch(repoProvider).currentUserId;
    if (h == null) return const Scaffold(body: LoadingView());
    final plan = ref.watch(planProvider(h.id));
    return Scaffold(
      appBar: AppBar(title: const Text('Abonelik')),
      body: ListView(padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, 40), children: [
        AsyncBody(
          value: plan,
          builder: (p) => Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.isFamily ? 'EmuYuva Aile' : 'Ücretsiz plan', style: context.t.titleLarge),
              const SizedBox(height: 8),
              Text('Üye: ${p.memberCount}/${p.maxMembers}\nAktif rehber: ${p.activeGuides}/${p.maxGuides}\nBu ay yapay zekâ: ${p.usedAi}/${p.aiOps} işlem\nBu ay transkripsiyon: ${(p.usedSeconds / 60).ceil()}/${(p.transcriptionSeconds / 60).round()} dk'),
              if (!p.isFamily && (p.activeGuides >= p.maxGuides || p.memberCount >= p.maxMembers)) ...[
                const SizedBox(height: 8),
                Text('Mevcut içeriğine erişimin ve dışa aktarma devam eder; yeni içerik veya üye eklemek için sınır aşılamaz.', style: context.t.bodySmall),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 18),
        BandCard(
          band: Band.burgundy,
          child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('EMUYUVA AİLE', style: TextStyle(fontFamily: mono, fontWeight: FontWeight.w700, letterSpacing: 1.3, fontSize: 12, color: Brand.gold)),
            SizedBox(height: 8),
            Text('• Yuvadaki herkes için reklamsız\n• Ayda 60 dakika sesle anlatma (ücretsizde 15)\n• Ayda 100 yapay zekâ rehber düzenleme (ücretsizde 30)\n• 500 aktif rehber (ücretsizde 100)\n• Her rehberin son 100 sürümü (ücretsizde 5)', style: TextStyle(height: 1.6)),
            SizedBox(height: 6),
            Text('Abonelik, satın aldığın kişi olarak bağladığın tek yuvaya fayda sağlar.', style: TextStyle(fontSize: 13)),
          ]),
        ),
        const SizedBox(height: 18),
        if (ref.watch(repoProvider).isDemo)
          const Text('Örnek yuvada satın alma yapılamaz.')
        else if (_error == 'purchases_not_configured')
          Panel(child: Text('Satın alma henüz yapılandırılmadı (RevenueCat anahtarı eksik). Bu derlemede abonelik satın alınamaz.', style: context.t.bodyMedium))
        else if (_error != null)
          StateView.error(const AppError('unknown'), onRetry: () {
            setState(() => _error = null);
            _load();
          })
        else if (_packages == null)
          const SizedBox(height: 80, child: LoadingView())
        else if (_packages!.isEmpty)
          Text('Mağazada şu an gösterilecek paket bulunamadı.', style: context.t.bodyMedium)
        else
          for (final p in _packages!)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: BusyButton(
                // Fiyat mağazadan gelir; uygulamada sabit fiyat yoktur.
                label: '${p.packageType == PackageType.annual ? 'Yıllık' : 'Aylık'} · ${p.storeProduct.priceString}',
                onPressed: () async {
                  try {
                    final ok = await purchaseService.buy(uid!, p);
                    if (ok) {
                      await _afterPurchase(h.id);
                      if (context.mounted) showSnack(context, 'EmuYuva Aile bu yuvada etkin');
                    }
                  } catch (e) {
                    if (context.mounted) showError(context, e);
                  }
                },
              ),
            ),
        if (!ref.watch(repoProvider).isDemo && _error == null) ...[
          BusyButton(
            outlined: true,
            label: 'Satın alımları geri yükle',
            onPressed: () async {
              try {
                final ok = await purchaseService.restore(uid!);
                if (ok) await _afterPurchase(h.id);
                if (context.mounted) showSnack(context, ok ? 'Aboneliğin geri yüklendi' : 'Geri yüklenecek aktif abonelik bulunamadı');
              } catch (e) {
                if (context.mounted) showError(context, e);
              }
            },
          ),
          const SizedBox(height: 10),
          BusyButton(
            outlined: true,
            label: 'Durumu yenile',
            onPressed: () async {
              try {
                await purchaseService.refresh(uid!);
                refreshHousehold(ref, h.id);
              } catch (e) {
                if (context.mounted) showError(context, e);
              }
            },
          ),
          TextButton(
            onPressed: () async {
              try {
                final url = await purchaseService.managementUrl(uid!);
                final fallback = Platform.isIOS ? 'https://apps.apple.com/account/subscriptions' : 'https://play.google.com/store/account/subscriptions';
                await launchUrl(Uri.parse(url ?? fallback), mode: LaunchMode.externalApplication);
              } catch (e) {
                if (context.mounted) showError(context, e);
              }
            },
            child: const Text('Aboneliği mağazada yönet'),
          ),
          Text('Abonelik, mağaza hesabın üzerinden yönetilir ve iptal edilene kadar otomatik yenilenir. Yenileme, dönem bitmeden en az 24 saat önce iptal edilmezse aynı ücretle gerçekleşir. İptal ettiğinde dönem sonuna kadar haklar sürer; verilerin silinmez.', style: context.t.bodySmall),
          Wrap(children: [
            TextButton(onPressed: () => context.push('/legal/terms'), child: const Text('Kullanım koşulları')),
            TextButton(onPressed: () => context.push('/legal/privacy'), child: const Text('Gizlilik')),
            TextButton(onPressed: () => launchUrl(Uri.parse(AppConfig.appleEula)), child: const Text('Apple standart EULA')),
          ]),
        ],
      ]),
    );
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
