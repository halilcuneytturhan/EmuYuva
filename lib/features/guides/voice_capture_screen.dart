import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../app/config.dart';
import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/turkish.dart';
import '../../core/widgets.dart';
import 'relative_date.dart';

enum _Step { record, transcript, review }

/// Sesten rehber: kaydet → backend'de metne çevir → düzelt → taslak → onay.
class VoiceCaptureScreen extends ConsumerStatefulWidget {
  const VoiceCaptureScreen({super.key});
  @override
  ConsumerState<VoiceCaptureScreen> createState() => _VoiceCaptureScreenState();
}

class _VoiceCaptureScreenState extends ConsumerState<VoiceCaptureScreen> {
  final _recorder = AudioRecorder();
  final _player = AudioPlayer();
  final _transcript = TextEditingController();
  _Step _step = _Step.record;
  RecordState _state = RecordState.stop;
  Duration _elapsed = Duration.zero;
  Timer? _ticker;
  String? _path;
  bool _permissionDenied = false;
  // Aynı kayıt / metin için tekrar denemede aynı anahtar: kota iki kez düşmez.
  String _transcribeKey = const Uuid().v4();
  String _draftKey = const Uuid().v4();
  Map<String, dynamic>? _draft;
  final List<_SuggestedTask> _tasks = [];

  static const _maxDuration = Duration(minutes: 10);

  @override
  void dispose() {
    _ticker?.cancel();
    _recorder.dispose();
    _player.dispose();
    _transcript.dispose();
    _deleteLocal();
    super.dispose();
  }

  void _deleteLocal() {
    final p = _path;
    if (p != null) File(p).delete().ignore();
  }

  /// Apple 5.1.2(i): kişisel veri üçüncü taraf yapay zekâya gitmeden önce
  /// sağlayıcı adıyla açık izin alınır. Onay cihazda saklanır; metin değişirse
  /// anahtar sürümü artırılarak yeniden sorulur.
  static const _consentKey = 'ai_consent_google_v1';

  Future<bool> _ensureConsent() async {
    if (await secureStorage.read(key: _consentKey) == 'yes') return true;
    if (!mounted) return false;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Yapay zekâ kullanımı için izin'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text(
              '"Sesle anlat" kullanırsan ses kaydın ve ondan çıkan metin, yazıya dökmek ve rehber taslağı hazırlamak için '
              "sunucumuz üzerinden Google'a (Gemini API) gönderilir.\n\n"
              '• Ses kaydı metne çevrilince sunucumuzdan silinir.\n'
              '• Taslağı kaydetmeden önce sen kontrol edersin.\n'
              '• İzin vermezsen rehberi yazarak oluşturabilirsin.',
            ),
            if (AppConfig.privacyUrl.isNotEmpty)
              TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () => launchUrl(Uri.parse(AppConfig.privacyUrl), mode: LaunchMode.inAppBrowserView),
                child: const Text('Gizlilik politikası'),
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İzin verme')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('İzin veriyorum')),
        ],
      ),
    );
    if (ok == true) {
      await secureStorage.write(key: _consentKey, value: 'yes');
      return true;
    }
    if (mounted) context.pushReplacement('/guide/new');
    return false;
  }

  Future<void> _start() async {
    if (!await _ensureConsent()) return;
    if (!await _recorder.hasPermission()) {
      setState(() => _permissionDenied = true);
      return;
    }
    _deleteLocal();
    final dir = await getTemporaryDirectory();
    _path = '${dir.path}/emuyuva_${DateTime.now().millisecondsSinceEpoch}.m4a';
    _transcribeKey = const Uuid().v4();
    await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 22050, numChannels: 1), path: _path!);
    _elapsed = Duration.zero;
    _tick();
    setState(() => _state = RecordState.record);
  }

  void _tick() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_state != RecordState.record) return;
      setState(() => _elapsed += const Duration(seconds: 1));
      if (_elapsed >= _maxDuration) _stop();
    });
  }

  Future<void> _pause() async {
    await _recorder.pause();
    setState(() => _state = RecordState.pause);
  }

  Future<void> _resume() async {
    await _recorder.resume();
    setState(() => _state = RecordState.record);
  }

  Future<void> _stop() async {
    _ticker?.cancel();
    final p = await _recorder.stop();
    if (p != null) await _player.setFilePath(p);
    setState(() => _state = RecordState.stop);
  }

  Future<void> _transcribe() async {
    final h = ref.read(activeHouseholdProvider).value;
    if (h == null || _path == null) return;
    try {
      final bytes = await File(_path!).readAsBytes();
      final text = await ref.read(repoProvider).transcribe(h.id, bytes, _elapsed.inSeconds, _transcribeKey);
      _deleteLocal();
      _path = null;
      setState(() {
        _transcript.text = text;
        _step = _Step.transcript;
      });
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _makeDraft() async {
    final h = ref.read(activeHouseholdProvider).value;
    if (h == null) return;
    try {
      final d = await ref.read(repoProvider).draftGuide(h.id, _transcript.text.trim(), _draftKey);
      DateTime today;
      try {
        today = tz.TZDateTime.now(tz.getLocation(h.timezone));
      } catch (_) {
        today = DateTime.now();
      }
      _tasks
        ..clear()
        ..addAll([
          for (final t in List<Map<String, dynamic>>.from(d['suggested_tasks'] ?? const []))
            _SuggestedTask(t['title'] as String, t['recurrence'] as String? ?? 'once', resolveRelativeDate(t['when_phrase'] as String? ?? '', today), t['when_phrase'] as String? ?? ''),
        ]);
      setState(() {
        _draft = d;
        _step = _Step.review;
      });
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _continueToEditor() {
    final approved = [
      for (final t in _tasks.where((t) => t.selected))
        {'title': t.title, 'recurrence': t.recurrence, 'starts_on': (t.date ?? DateTime.now()).toIso8601String()},
    ];
    context.pushReplacement('/guide/new', extra: {..._draft!, 'approved_tasks': approved});
  }

  @override
  Widget build(BuildContext context) {
    final busy = _state != RecordState.stop;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Sesle anlat')),
        body: SafeArea(
          child: switch (_step) {
            _Step.record => _recordView(context),
            _Step.transcript => _transcriptView(context),
            _Step.review => _reviewView(context),
          },
        ),
      ),
    );
  }

  Widget _recordView(BuildContext context) {
    final mm = _elapsed.inMinutes.toString().padLeft(2, '0');
    final ss = (_elapsed.inSeconds % 60).toString().padLeft(2, '0');
    final hasRecording = _state == RecordState.stop && _path != null && _elapsed > Duration.zero;
    return ListView(padding: const EdgeInsets.all(kSide), children: [
      Panel(
        child: Text(
          "Kaydın ve metin, yazıya dökmek ve rehber taslağı hazırlamak için sunucumuz üzerinden Google'a (Gemini API) gönderilir. "
          'Ses kaydı metin oluşunca silinir. Taslağı kaydetmeden önce sen kontrol edersin.',
          style: context.t.bodySmall,
        ),
      ),
      const SizedBox(height: 40),
      Center(child: Semantics(liveRegion: true, label: 'Kayıt süresi $mm dakika $ss saniye', child: Text('$mm:$ss', style: context.t.headlineMedium?.copyWith(fontFamily: mono, fontSize: 48)))),
      const SizedBox(height: 8),
      Center(child: Text(switch (_state) { RecordState.record => 'Kaydediliyor…', RecordState.pause => 'Duraklatıldı', _ => hasRecording ? 'Kayıt hazır' : 'En fazla 10 dakika' }, style: context.t.bodySmall)),
      const SizedBox(height: 32),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        if (_state == RecordState.stop)
          _BigButton(icon: Icons.mic_rounded, label: hasRecording ? 'Yeniden kaydet' : 'Kaydı başlat', onTap: _start)
        else ...[
          _BigButton(icon: _state == RecordState.record ? Icons.pause_rounded : Icons.play_arrow_rounded, label: _state == RecordState.record ? 'Duraklat' : 'Devam et', onTap: _state == RecordState.record ? _pause : _resume, small: true),
          const SizedBox(width: 24),
          _BigButton(icon: Icons.stop_rounded, label: 'Kaydı bitir', onTap: _stop),
        ],
      ]),
      if (hasRecording) ...[
        const SizedBox(height: 28),
        StreamBuilder<PlayerState>(
          stream: _player.playerStateStream,
          builder: (context, snap) {
            final playing = snap.data?.playing ?? false;
            return OutlinedButton.icon(
              icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
              label: Text(playing ? 'Duraklat' : 'Kaydı dinle'),
              onPressed: () async {
                if (playing) {
                  await _player.pause();
                } else {
                  if (_player.processingState == ProcessingState.completed) await _player.seek(Duration.zero);
                  await _player.play();
                }
              },
            );
          },
        ),
        const SizedBox(height: 10),
        BusyButton(label: 'Metne dönüştür', icon: Icons.text_snippet_outlined, onPressed: _transcribe),
      ],
      if (_permissionDenied) ...[
        const SizedBox(height: 24),
        Panel(child: Text('Mikrofon izni verilmedi. Ayarlardan izin verebilir ya da rehberi yazarak oluşturabilirsin.', style: context.t.bodyMedium)),
      ],
      const SizedBox(height: 24),
      TextButton(onPressed: () => context.pushReplacement('/guide/new'), child: const Text('Yazarak devam et')),
    ]);
  }

  Widget _transcriptView(BuildContext context) => ListView(
        padding: EdgeInsets.fromLTRB(kSide, 0, kSide, kSide + MediaQuery.viewInsetsOf(context).bottom),
        children: [
          Text('Metni kontrol et', style: context.t.headlineSmall),
          const SizedBox(height: 6),
          Text('Yanlış anlaşılan kelimeleri düzelt. Taslak bu metinden hazırlanır.', style: context.t.bodySmall),
          const SizedBox(height: 14),
          TextField(
            controller: _transcript,
            minLines: 8,
            maxLines: 20,
            maxLength: 12000,
            onChanged: (_) => _draftKey = const Uuid().v4(),
            decoration: const InputDecoration(alignLabelWithHint: true, labelText: 'Metin'),
          ),
          const SizedBox(height: 14),
          BusyButton(label: 'Rehber taslağı oluştur', icon: Icons.auto_awesome_outlined, onPressed: _makeDraft),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => context.pushReplacement('/guide/new', extra: {'title': '', 'steps': _transcript.text.split(RegExp(r'(?<=[.!?])\s+')).where((s) => s.trim().isNotEmpty).toList()}),
            child: const Text('Yapay zekâ olmadan, metinle devam et'),
          ),
        ],
      );

  Widget _reviewView(BuildContext context) {
    final d = _draft!;
    final steps = List<String>.from(d['steps'] ?? const []);
    final questions = List<String>.from(d['open_questions'] ?? const []);
    return ListView(padding: const EdgeInsets.all(kSide), children: [
      Text('Taslak hazır', style: context.t.headlineSmall),
      const SizedBox(height: 6),
      Text('Bir sonraki ekranda her alanı düzenleyebilirsin. Hiçbir şey sen kaydetmeden oluşturulmaz.', style: context.t.bodySmall),
      const SizedBox(height: 16),
      BandCard(
        band: Band.burgundy,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(d['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19)),
          const SizedBox(height: 8),
          for (var i = 0; i < steps.length; i++) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${i + 1}. ${steps[i]}')),
        ]),
      ),
      if (questions.isNotEmpty) ...[
        const SizedBox(height: 16),
        Text('NETLEŞTİRİLECEKLER', style: context.t.labelMedium),
        for (final q in questions) Padding(padding: const EdgeInsets.only(top: 6), child: Text('• $q')),
      ],
      if (_tasks.isNotEmpty) ...[
        const SizedBox(height: 20),
        Text('ÖNERİLEN İŞLER', style: context.t.labelMedium),
        const SizedBox(height: 4),
        Text('Yalnızca işaretlediklerin, rehber kaydedilince oluşturulur.', style: context.t.bodySmall),
        for (final t in _tasks)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: t.selected,
            onChanged: (v) => setState(() => t.selected = v!),
            title: Text(t.title),
            subtitle: Text(t.date != null ? '"${t.phrase}" → ${trDate(t.date!, weekday: true)}' : 'Tarih söylenmedi · bugünden başlar, sonra değiştirebilirsin'),
            secondary: IconButton(
              tooltip: 'Tarihi seç',
              icon: const Icon(Icons.event_outlined),
              onPressed: () async {
                final picked = await showDatePicker(context: context, initialDate: t.date ?? DateTime.now(), firstDate: DateTime.now().subtract(const Duration(days: 1)), lastDate: DateTime.now().add(const Duration(days: 730)));
                if (picked != null) setState(() => t.date = picked);
              },
            ),
          ),
      ],
      const SizedBox(height: 24),
      FilledButton(onPressed: _continueToEditor, child: const Text('Düzenle ve kaydet')),
    ]);
  }
}

class _SuggestedTask {
  _SuggestedTask(this.title, this.recurrence, this.date, this.phrase);
  final String title, recurrence, phrase;
  DateTime? date;
  bool selected = false;
}

class _BigButton extends StatelessWidget {
  const _BigButton({required this.icon, required this.label, required this.onTap, this.small = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final size = small ? 64.0 : 84.0;
    return Column(children: [
      Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Ink(
            width: size,
            height: size,
            decoration: BoxDecoration(shape: BoxShape.circle, color: small ? context.c.panel : Brand.burgundy, boxShadow: [if (!small) BoxShadow(color: Brand.burgundy.withValues(alpha: 0.35), blurRadius: 20, offset: const Offset(0, 8))]),
            child: Icon(icon, size: size * 0.45, color: small ? context.c.ink : Brand.cream),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(label, style: context.t.bodySmall),
    ]);
  }
}

