import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/turkish.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/recurrence.dart';

/// İş oluşturma ve düzenleme. Düzenlemede tekrar düzeni için
/// "yalnız bu" / "bu ve sonrakiler" seçimi açıkça sorulur.
class TaskEditorScreen extends ConsumerStatefulWidget {
  const TaskEditorScreen({super.key, this.occurrenceId, this.guideId, this.prefillTitle});
  final String? occurrenceId, guideId, prefillTitle;
  @override
  ConsumerState<TaskEditorScreen> createState() => _TaskEditorScreenState();
}

class _TaskEditorScreenState extends ConsumerState<TaskEditorScreen> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.prefillTitle ?? '');
  final _desc = TextEditingController();
  DateTime _date = dateOnly(DateTime.now());
  TimeOfDay? _time;
  Recurrence _rec = Recurrence.once;
  final Set<int> _weekdays = {};
  int _priority = 1;
  String? _assignee, _backup, _guide;
  int? _remind;
  bool _dirty = false, _loading = false;
  TaskItem? _original;

  @override
  void initState() {
    super.initState();
    _guide = widget.guideId;
    _assignee = ref.read(repoProvider).currentUserId;
    if (widget.occurrenceId != null) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final t = await ref.read(repoProvider).task(widget.occurrenceId!);
      final s = t.series;
      setState(() {
        _original = t;
        _title.text = s.title;
        _desc.text = s.description;
        _date = t.dueOn;
        _time = s.dueTime == null ? null : TimeOfDay(hour: int.parse(s.dueTime!.split(':')[0]), minute: int.parse(s.dueTime!.split(':')[1]));
        _rec = s.recurrence;
        _weekdays.addAll(s.weekdays);
        _priority = s.priority;
        _assignee = t.assigneeId;
        _backup = s.backupId;
        _guide = s.guideId;
        _remind = s.remindMinutesBefore;
      });
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    super.dispose();
  }

  void _touch(VoidCallback f) => setState(() {
    f();
    _dirty = true;
  });

  TaskSeries _series() => TaskSeries(
    id: _original?.series.id ?? '',
    title: _title.text.trim(),
    description: _desc.text.trim(),
    recurrence: _rec,
    weekdays: _rec == Recurrence.weekdays ? (_weekdays.toList()..sort()) : const [],
    monthDay: _rec == Recurrence.monthly ? _date.day : null,
    dueTime: _time == null ? null : '${_time!.hour.toString().padLeft(2, '0')}:${_time!.minute.toString().padLeft(2, '0')}',
    priority: _priority,
    assigneeId: _assignee,
    backupId: _backup,
    guideId: _guide,
    remindMinutesBefore: _remind,
    startsOn: _date,
  );

  Future<void> _save(String householdId) async {
    if (!_form.currentState!.validate()) return;
    if (_rec == Recurrence.weekdays && _weekdays.isEmpty) {
      showSnack(context, 'En az bir gün seç');
      return;
    }
    final repo = ref.read(repoProvider);
    // Özel rehbere bağlıysa ve sorumlu rehberi göremiyorsa uyar.
    if (_guide != null && _assignee != null && _assignee != repo.currentUserId) {
      final g = await ref.read(guideProvider(_guide!).future);
      final canSee = g.visibility == GuideVisibility.household || g.createdBy == _assignee || g.sharedWith.contains(_assignee);
      if (!canSee && mounted) {
        final go = await confirm(
          context,
          'Rehber paylaşılmamış',
          'Seçtiğin kişi bağlı rehberi göremiyor. İş atanır ama rehber içeriği otomatik açılmaz. Rehberi paylaşmak için rehberin görünürlüğünü düzenleyebilirsin.',
          ok: 'Yine de kaydet',
        );
        if (!go) return;
      }
    }
    try {
      if (_original == null) {
        await repo.createTask(householdId, _series());
      } else {
        var futureToo = true;
        if (_original!.series.recurrence != Recurrence.once && mounted) {
          final scope = await showDialog<String>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('Hangi gerçekleşmeler değişsin?'),
              content: const Text('Bu tekrarlayan bir iş. Değişiklik yalnız bu tarihe mi, yoksa bundan sonrakilere de mi uygulansın?'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c), child: const Text('Vazgeç')),
                TextButton(onPressed: () => Navigator.pop(c, 'this'), child: const Text('Yalnız bu')),
                TextButton(onPressed: () => Navigator.pop(c, 'future'), child: const Text('Bu ve sonrakiler')),
              ],
            ),
          );
          if (scope == null) return;
          futureToo = scope == 'future';
        }
        await repo.updateTask(_original!.id, _series(), futureToo: futureToo, dueOn: _date);
      }
      refreshHousehold(ref, householdId);
      _dirty = false;
      if (mounted) {
        showSnack(context, 'İş kaydedildi');
        context.pop();
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = ref.watch(activeHouseholdProvider).value;
    if (h == null || _loading) return const Scaffold(body: LoadingView());
    final members = ref.watch(membersProvider(h.id)).value ?? const [];
    final guides = ref.watch(guidesProvider(h.id)).value ?? const [];
    final preview = _series();
    final next = nextDue(preview, _date);
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop && await confirmDiscard(context) && context.mounted) {
          _dirty = false;
          context.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(_original == null ? 'Yeni iş' : 'İşi düzenle')),
        body: Form(
          key: _form,
          child: ListView(
            padding: EdgeInsets.fromLTRB(kSide, 0, kSide, 24 + MediaQuery.viewInsetsOf(context).bottom),
            children: [
              TextFormField(
                controller: _title,
                autofocus: _original == null && widget.prefillTitle == null,
                maxLength: 120,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Başlık', hintText: 'Örn. Çöpleri çıkar'),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Bir başlık yaz' : null,
                onChanged: (_) => _dirty = true,
              ),
              const SectionLabelInline('Ne zaman?'),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.event_outlined),
                      label: Text(trDate(_date, weekday: true), overflow: TextOverflow.ellipsis),
                      onPressed: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: _date,
                          firstDate: DateTime.now().subtract(const Duration(days: 365)),
                          lastDate: DateTime.now().add(const Duration(days: 730)),
                          locale: const Locale('tr'),
                        );
                        if (d != null) _touch(() => _date = d);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.schedule_rounded),
                    label: Text(_time == null ? 'Saat yok' : _time!.format(context)),
                    onPressed: () async {
                      final t = await showTimePicker(context: context, initialTime: _time ?? const TimeOfDay(hour: 9, minute: 0));
                      _touch(() => _time = t);
                    },
                  ),
                ],
              ),
              const SectionLabelInline('Tekrar'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final r in Recurrence.values)
                    ChoiceChip(
                      label: Text(switch (r) {
                        Recurrence.once => 'Tek sefer',
                        Recurrence.daily => 'Her gün',
                        Recurrence.weekdays => 'Seçili günler',
                        Recurrence.weekly => 'Her hafta',
                        Recurrence.monthly => 'Her ay',
                      }),
                      selected: _rec == r,
                      onSelected: (_) => _touch(() => _rec = r),
                    ),
                ],
              ),
              if (_rec == Recurrence.weekdays) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  children: [
                    for (var d = 1; d <= 7; d++)
                      FilterChip(label: Text(weekdayShort[d - 1]), selected: _weekdays.contains(d), onSelected: (v) => _touch(() => v ? _weekdays.add(d) : _weekdays.remove(d))),
                  ],
                ),
              ],
              if (_rec != Recurrence.once)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text('${recurrenceLabel(preview)}${next != null ? ' · Sonraki: ${trDate(next)}' : ''}', style: context.t.bodySmall),
                ),
              const SectionLabelInline('Kim yapacak?'),
              DropdownButtonFormField<String?>(
                initialValue: members.any((m) => m.userId == _assignee) ? _assignee : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Sorumlu'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Atanmamış')),
                  for (final m in members) DropdownMenuItem(value: m.userId, child: Text(m.name)),
                ],
                onChanged: (v) => _touch(() => _assignee = v),
              ),
              const SizedBox(height: 8),
              MoreOptions(
                title: 'Daha fazla seçenek',
                subtitle: 'Not, yedek kişi, hatırlatma',
                initiallyExpanded: widget.guideId != null || _original != null && (_desc.text.isNotEmpty || _backup != null || _guide != null || _remind != null),
                children: [
                  TextFormField(
                    controller: _desc,
                    maxLines: 3,
                    minLines: 1,
                    maxLength: 2000,
                    decoration: const InputDecoration(labelText: 'Açıklama (isteğe bağlı)'),
                    onChanged: (_) => _dirty = true,
                  ),
                  DropdownButtonFormField<String?>(
                    initialValue: members.any((m) => m.userId == _backup) ? _backup : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Yedek kişi (isteğe bağlı)'),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('Yok')),
                      for (final m in members.where((m) => m.userId != _assignee)) DropdownMenuItem(value: m.userId, child: Text(m.name)),
                    ],
                    onChanged: (v) => _touch(() => _backup = v),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final p in [0, 1, 2]) ChoiceChip(label: Text(['Düşük', 'Normal', 'Yüksek'][p]), selected: _priority == p, onSelected: (_) => _touch(() => _priority = p)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String?>(
                    initialValue: guides.any((g) => g.id == _guide) ? _guide : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Bağlı rehber (isteğe bağlı)'),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('Yok')),
                      for (final g in guides)
                        DropdownMenuItem(
                          value: g.id,
                          child: Text(g.title, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => _touch(() => _guide = v),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    initialValue: _remind,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: 'Hatırlatma', helperText: _time == null && _remind != null ? 'Saat seçilmediği için hatırlatma sabah 09.00\'da gelir.' : null),
                    items: const [
                      DropdownMenuItem(value: null, child: Text('Yok')),
                      DropdownMenuItem(value: 0, child: Text('Zamanında')),
                      DropdownMenuItem(value: 30, child: Text('30 dk önce')),
                      DropdownMenuItem(value: 120, child: Text('2 saat önce')),
                      DropdownMenuItem(value: 1440, child: Text('1 gün önce')),
                    ],
                    onChanged: (v) => _touch(() => _remind = v),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              BusyButton(label: 'Kaydet', onPressed: () => _save(h.id)),
            ],
          ),
        ),
      ),
    );
  }
}

class SectionLabelInline extends StatelessWidget {
  const SectionLabelInline(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 10),
    child: Semantics(header: true, child: Text(trUpper(text), style: context.t.labelMedium)),
  );
}
