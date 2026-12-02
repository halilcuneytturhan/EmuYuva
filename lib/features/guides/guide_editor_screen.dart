import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/errors.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../tasks/task_editor_screen.dart' show SectionLabelInline;
import 'templates.dart';

class _PendingFile {
  _PendingFile(this.name, this.mime, this.bytes);
  final String name, mime;
  final Uint8List bytes;
}

/// Yeni rehber / düzenleme. [draft] sesten gelen, kullanıcının onaylayacağı taslaktır.
class GuideEditorScreen extends ConsumerStatefulWidget {
  const GuideEditorScreen({super.key, this.guideId, this.template, this.draft});
  final String? guideId, template;
  final Map<String, dynamic>? draft;
  @override
  ConsumerState<GuideEditorScreen> createState() => _GuideEditorScreenState();
}

class _GuideEditorScreenState extends ConsumerState<GuideEditorScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _summary = TextEditingController();
  final _location = TextEditingController();
  final _contactName = TextEditingController();
  final _contactPhone = TextEditingController();
  final _tags = TextEditingController();
  final List<TextEditingController> _steps = [];
  List<String> _openQuestions = [];
  String _category = 'genel';
  GuideVisibility _visibility = GuideVisibility.household;
  final Set<String> _sharedWith = {};
  final List<_PendingFile> _files = [];
  Guide? _original;
  late String _id = widget.guideId ?? const Uuid().v4();
  bool _dirty = false, _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.guideId != null) {
      _load();
    } else if (widget.draft != null) {
      _applyDraft(widget.draft!);
    } else if (widget.template == 'pick') {
      WidgetsBinding.instance.addPostFrameCallback((_) => _pickTemplate());
    }
    if (_steps.isEmpty) _steps.add(TextEditingController());
  }

  void _applyDraft(Map<String, dynamic> d) {
    _title.text = d['title'] ?? '';
    _summary.text = d['summary'] ?? '';
    _category = guideCategories.containsKey(d['category']) ? d['category'] : 'genel';
    _steps
      ..clear()
      ..addAll([for (final s in List<String>.from(d['steps'] ?? const [])) TextEditingController(text: s)]);
    _openQuestions = List<String>.from(d['open_questions'] ?? const []);
    _dirty = true;
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final g = await ref.read(repoProvider).guide(widget.guideId!);
      _fill(g);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _fill(Guide g) {
    _original = g;
    _id = g.id;
    _title.text = g.title;
    _summary.text = g.summary;
    _location.text = g.locationHint;
    _contactName.text = g.contactName;
    _contactPhone.text = g.contactPhone;
    _tags.text = g.tags.join(', ');
    _category = g.category;
    _visibility = g.visibility;
    _sharedWith
      ..clear()
      ..addAll(g.sharedWith);
    for (final c in _steps) {
      c.dispose();
    }
    _steps
      ..clear()
      ..addAll([for (final s in g.steps) TextEditingController(text: s)]);
    if (_steps.isEmpty) _steps.add(TextEditingController());
  }

  Future<void> _pickTemplate() async {
    final t = await showModalBottomSheet<GuideTemplate>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SectionLabel('Bir şablon seç'),
              for (final t in guideTemplates)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: kSide),
                  title: Text(t.title, style: c.t.titleMedium),
                  subtitle: Text(t.hint, style: c.t.bodySmall),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pop(c, t),
                ),
            ],
          ),
        ),
      ),
    );
    if (t == null) return;
    setState(() {
      _category = t.category;
      _title.text = '';
      for (final c in _steps) {
        c.dispose();
      }
      _steps
        ..clear()
        ..addAll([for (final s in t.steps) TextEditingController(text: '$s ')]);
      _dirty = true;
    });
  }

  @override
  void dispose() {
    for (final c in [_title, _summary, _location, _contactName, _contactPhone, _tags, ..._steps]) {
      c.dispose();
    }
    super.dispose();
  }

  Guide _build(String householdId) => Guide(
    id: _id,
    householdId: householdId,
    title: _title.text.trim(),
    summary: _summary.text.trim(),
    category: _category,
    steps: [
      for (final c in _steps)
        if (c.text.trim().isNotEmpty) c.text.trim(),
    ],
    locationHint: _location.text.trim(),
    contactName: _contactName.text.trim(),
    contactPhone: _contactPhone.text.trim(),
    tags: _tags.text.split(',').map((t) => t.trim().replaceAll('#', '')).where((t) => t.isNotEmpty).toSet().toList(),
    visibility: _visibility,
    sharedWith: _visibility == GuideVisibility.selected ? _sharedWith.toList() : const [],
    createdBy: _original?.createdBy,
    version: _original?.version ?? 0,
  );

  Future<void> _save(String householdId, {int? forceVersion}) async {
    if (!_form.currentState!.validate()) return;
    final g = _build(householdId);
    if (looksSensitive('${g.title} ${g.summary} ${g.steps.join(' ')}') && forceVersion == null) {
      final go = await confirm(
        context,
        'Hassas bilgi olabilir',
        'Bu rehberde şifre, parola ya da kart bilgisine benzeyen bir şey var. EmuYuva bir parola yöneticisi değildir; bu tür bilgileri güvenli bir parola yöneticisinde saklamanı öneririz.',
        ok: 'Yine de kaydet',
      );
      if (!go) return;
    }
    final repo = ref.read(repoProvider);
    try {
      final res = await repo.saveGuide(g, expectedVersion: forceVersion ?? _original?.version);
      for (final f in List.of(_files)) {
        await repo.uploadAttachment(householdId, res.id, f.bytes, f.mime, f.name);
        _files.remove(f);
      }
      // Sesten gelen ve kullanıcının onayladığı iş önerileri, rehber kaydedilince oluşturulur.
      final approved = List<Map<String, dynamic>>.from(widget.draft?['approved_tasks'] ?? const []);
      if (approved.isNotEmpty && widget.guideId == null && _original == null) {
        for (final t in approved) {
          await repo.createTask(
            householdId,
            TaskSeries(
              id: '',
              title: t['title'] as String,
              guideId: res.id,
              assigneeId: repo.currentUserId,
              recurrence: Recurrence.values.firstWhere((r) => r.name == t['recurrence'], orElse: () => Recurrence.once),
              startsOn: dateOnly(DateTime.parse(t['starts_on'] as String)),
            ),
          );
        }
        widget.draft!['approved_tasks'] = const [];
      }
      refreshHousehold(ref, householdId);
      ref.invalidate(guideProvider(res.id));
      _dirty = false;
      if (!mounted) return;
      showSnack(context, 'Rehber kaydedildi');
      if (widget.guideId == null) {
        context.pushReplacement('/guides/${res.id}');
      } else {
        context.pop();
      }
    } on AppError catch (e) {
      if (!mounted) return;
      if (e.isConflict) return _resolveConflict(householdId);
      if (e.isOffline) {
        showSnack(context, 'Çevrimdışısın. Rehber kaydedilmek üzere sıraya alındı; Ayarlar > Senkronizasyon\'dan izleyebilirsin.');
        _dirty = false;
        context.pop();
        return;
      }
      showError(context, e);
    }
  }

  /// Eşzamanlı düzenleme: hiçbir taraf sessizce ezilmez.
  Future<void> _resolveConflict(String householdId) async {
    final latest = await ref.read(repoProvider).guide(_id);
    if (!mounted) return;
    final mine = _build(householdId);
    final choice = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(kSide, 0, kSide, kSide),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Bu rehber sen düzenlerken değişti', style: c.t.headlineSmall),
              const SizedBox(height: 12),
              Text('SENİN SÜRÜMÜN', style: c.t.labelMedium),
              Text('${mine.title}\n${mine.steps.asMap().entries.map((e) => '${e.key + 1}. ${e.value}').join('\n')}'),
              const SizedBox(height: 12),
              Text('GÜNCEL SÜRÜM (${latest.version})', style: c.t.labelMedium),
              Text('${latest.title}\n${latest.steps.asMap().entries.map((e) => '${e.key + 1}. ${e.value}').join('\n')}'),
              const SizedBox(height: 18),
              FilledButton(onPressed: () => Navigator.pop(c, 'mine'), child: const Text('Benim sürümümü kaydet')),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: () => Navigator.pop(c, 'theirs'), child: const Text('Güncel sürümü aç, değişikliklerimi bırak')),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: () => Navigator.pop(c, 'copy'), child: const Text('Benimkini ayrı rehber olarak kaydet')),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'mine':
        await _save(householdId, forceVersion: latest.version);
      case 'theirs':
        setState(() => _fill(latest));
        _dirty = false;
      case 'copy':
        setState(() {
          _original = null;
          _id = const Uuid().v4();
          _title.text = '${_title.text} (kopya)';
        });
        await _save(householdId);
    }
  }

  Future<void> _addPhoto(ImageSource source) async {
    // Yeniden kodlama (imageQuality/maxWidth) fotoğrafın konum dahil EXIF verisini kaldırır.
    final x = await ImagePicker().pickImage(source: source, imageQuality: 85, maxWidth: 2400, requestFullMetadata: false);
    if (x == null) return;
    final bytes = await x.readAsBytes();
    if (bytes.length > 15 * 1024 * 1024) {
      if (mounted) showSnack(context, const AppError('file_too_large').message);
      return;
    }
    setState(() {
      _files.add(_PendingFile('foto_${_files.length + 1}.jpg', 'image/jpeg', bytes));
      _dirty = true;
    });
  }

  Future<void> _addPdf() async {
    final res = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    if (res.isEmpty || res.single.path == null) return;
    final f = res.single;
    final bytes = await File(f.path!).readAsBytes();
    if (bytes.length > 15 * 1024 * 1024) {
      if (mounted) showSnack(context, const AppError('file_too_large').message);
      return;
    }
    setState(() {
      _files.add(_PendingFile(f.name, 'application/pdf', bytes));
      _dirty = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final h = ref.watch(activeHouseholdProvider).value;
    if (h == null || _loading) return const Scaffold(body: LoadingView());
    final me = ref.watch(repoProvider).currentUserId;
    final members = (ref.watch(membersProvider(h.id)).value ?? const []).where((m) => m.userId != me).toList();
    final canChangeVisibility = _original == null || _original!.createdBy == me || (_original!.visibility == GuideVisibility.household && h.canManage);

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop && await confirmDiscard(context) && context.mounted) {
          _dirty = false;
          context.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_original == null ? 'Yeni rehber' : 'Rehberi düzenle'),
          actions: [if (_original == null) TextButton(onPressed: _pickTemplate, child: const Text('Şablon'))],
        ),
        body: Form(
          key: _form,
          onChanged: () => _dirty = true,
          child: ListView(
            padding: EdgeInsets.fromLTRB(kSide, 0, kSide, 32 + MediaQuery.viewInsetsOf(context).bottom),
            children: [
              if (_openQuestions.isNotEmpty) ...[
                BandCard(
                  band: Band.gold,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'NETLEŞTİRİLECEKLER',
                        style: TextStyle(fontFamily: mono, fontWeight: FontWeight.w700, fontSize: 11.5, letterSpacing: 1.2),
                      ),
                      const SizedBox(height: 6),
                      const Text('Taslakta tahmin yapılmadı; bu soruların cevabını adımlara sen ekle:'),
                      for (final q in _openQuestions)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text('• $q', style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              TextFormField(
                controller: _title,
                maxLength: 120,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Başlık', hintText: 'Örn. Kombi basıncı düşerse'),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Bir başlık yaz' : null,
              ),
              const SectionLabelInline('Adımlar'),
              ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                onReorderItem: (a, b) => setState(() {
                  _steps.insert(b, _steps.removeAt(a));
                  _dirty = true;
                }),
                children: [
                  for (var i = 0; i < _steps.length; i++)
                    Padding(
                      key: ObjectKey(_steps[i]),
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ReorderableDragStartListener(
                            index: i,
                            child: Semantics(
                              label: 'Adım ${i + 1}, sürükleyerek taşı',
                              child: const Padding(padding: EdgeInsets.fromLTRB(0, 14, 8, 0), child: Icon(Icons.drag_indicator_rounded)),
                            ),
                          ),
                          Expanded(
                            child: TextFormField(
                              controller: _steps[i],
                              minLines: 1,
                              maxLines: 5,
                              maxLength: 2000,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: InputDecoration(labelText: 'Adım ${i + 1}', counterText: ''),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Adım ${i + 1}\'i sil',
                            icon: const Icon(Icons.remove_circle_outline_rounded),
                            onPressed: _steps.length == 1 ? null : () => setState(() => _steps.removeAt(i).dispose()),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(icon: const Icon(Icons.add_rounded), label: const Text('Adım ekle'), onPressed: () => setState(() => _steps.add(TextEditingController()))),
              ),
              MoreOptions(
                title: 'Daha fazla (fotoğraf, konum, kişi, etiket…)',
                initiallyExpanded: _files.isNotEmpty || _summary.text.isNotEmpty || _location.text.isNotEmpty || _contactName.text.isNotEmpty || _contactPhone.text.isNotEmpty || _tags.text.isNotEmpty,
                children: [
                  TextFormField(
                    controller: _summary,
                    maxLength: 600,
                    minLines: 1,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Kısa açıklama (isteğe bağlı)'),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: _category,
                    decoration: const InputDecoration(labelText: 'Kategori'),
                    items: [for (final e in guideCategories.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                    onChanged: (v) => setState(() => _category = v ?? 'genel'),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _location,
                    maxLength: 400,
                    minLines: 1,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Konum tarifi', hintText: 'Örn. Mutfak, buzdolabının sağındaki dolap'),
                  ),
                  TextFormField(
                    controller: _contactName,
                    decoration: const InputDecoration(labelText: 'İlgili kişi'),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _contactPhone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Telefon'),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _tags,
                    decoration: const InputDecoration(labelText: 'Etiketler', hintText: 'virgülle ayır: mutfak, kış'),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final f in _files) InputChip(label: Text(f.name), onDeleted: () => setState(() => _files.remove(f))),
                      ActionChip(avatar: const Icon(Icons.photo_camera_outlined, size: 18), label: const Text('Fotoğraf çek'), onPressed: () => _addPhoto(ImageSource.camera)),
                      ActionChip(avatar: const Icon(Icons.photo_library_outlined, size: 18), label: const Text('Galeriden'), onPressed: () => _addPhoto(ImageSource.gallery)),
                      ActionChip(avatar: const Icon(Icons.picture_as_pdf_outlined, size: 18), label: const Text('PDF'), onPressed: _addPdf),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('Fotoğraflardaki konum bilgisi yüklemeden önce kaldırılır. En fazla 15 MB.', style: context.t.bodySmall),
                  ),
                ],
              ),
              const SectionLabelInline('Kimler görebilir?'),
              if (!canChangeVisibility)
                Text('Görünürlüğü yalnızca rehberi oluşturan kişi değiştirebilir.', style: context.t.bodySmall)
              else ...[
                RadioGroup<GuideVisibility>(
                  groupValue: _visibility,
                  onChanged: (v) => setState(() {
                    _visibility = v!;
                    _dirty = true;
                  }),
                  child: const Column(
                    children: [
                      RadioListTile(contentPadding: EdgeInsets.zero, value: GuideVisibility.household, title: Text('Yuvadaki herkes')),
                      RadioListTile(contentPadding: EdgeInsets.zero, value: GuideVisibility.selected, title: Text('Seçtiğim kişiler')),
                      RadioListTile(contentPadding: EdgeInsets.zero, value: GuideVisibility.private, title: Text('Sadece ben'), subtitle: Text('Yuva sahibi ve yöneticiler de göremez.')),
                    ],
                  ),
                ),
                if (_visibility == GuideVisibility.selected)
                  for (final m in members)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _sharedWith.contains(m.userId),
                      title: Text(m.name),
                      onChanged: (v) => setState(() => v! ? _sharedWith.add(m.userId) : _sharedWith.remove(m.userId)),
                    ),
              ],
              const SizedBox(height: 28),
              BusyButton(label: 'Kaydet', onPressed: () => _save(h.id)),
            ],
          ),
        ),
      ),
    );
  }
}
