import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../core/errors.dart';
import '../core/turkish.dart';
import 'models.dart';
import 'recurrence.dart';
import 'repository.dart';

/// "Örnek yuvayı keşfet" için bellekte çalışan, sunucuya hiçbir şey
/// göndermeyen depo. Uygulama kapanınca sıfırlanır.
class DemoRepository implements YuvaRepository {
  DemoRepository() {
    _seed();
  }

  static const me = 'demo-sen';
  static const elif = 'demo-elif';
  static const can = 'demo-can';
  static const householdId = 'demo-yuva';
  static const _uuid = Uuid();

  final _members = <Member>[
    const Member(userId: me, name: 'Sen', role: MemberRole.owner),
    const Member(userId: elif, name: 'Elif (örnek)', role: MemberRole.admin),
    const Member(userId: can, name: 'Can (örnek)', role: MemberRole.member),
  ];
  final _guides = <String, Guide>{};
  final _tasks = <String, TaskItem>{};
  final _feedback = <Feedback>[];
  final _handovers = <Handover>[];
  final _activity = <Activity>[];
  final _versions = <String, List<GuideVersion>>{};

  @override
  bool get isDemo => true;
  @override
  String? get currentUserId => me;

  void _seed() {
    final now = DateTime.now();
    final today = dateOnly(now);
    Guide g(String title, String cat, List<String> steps, {String summary = '', GuideVisibility vis = GuideVisibility.household, String by = me, bool pinned = false, String location = ''}) {
      final id = _uuid.v4();
      final guide = Guide(id: id, householdId: householdId, title: title, summary: summary, category: cat, steps: steps, visibility: vis, createdBy: by, updatedBy: by, pinned: pinned, updatedAt: now.subtract(const Duration(days: 2)), locationHint: location);
      _guides[id] = guide;
      _versions[id] = [GuideVersion(version: 1, title: title, steps: steps, createdAt: now.subtract(const Duration(days: 2)), editedBy: by)];
      return guide;
    }

    final kombi = g('Kombi basıncı düşerse', 'cihaz', [
      'Kombinin altındaki gri musluğu bul.',
      'Göstergedeki ibre 1 ile 1,5 bar arasına gelene kadar musluğu yavaşça aç.',
      'Musluğu kapat ve kombiyi yeniden başlat.',
    ], summary: 'Kışın ayda bir kontrol etmek yeterli.', pinned: true, location: 'Mutfak, buzdolabının sağındaki dolap');
    g('Yedek anahtarlar nerede?', 'konum', ['Antredeki ayakkabılığın en üst çekmecesi.', 'Mavi anahtarlık: bodrum, kırmızı: bahçe kapısı.'], pinned: true);
    final pamuk = g('Pamuk\'un günlük düzeni', 'evcil', [
      'Sabah 08.00 civarı yarım kap kuru mama.',
      'Akşam 19.00 civarı yaş mama; kabı yıkayıp kurut.',
      'Su kabını her sabah tazele.',
    ], by: elif);
    g('Haftalık market listesi', 'alisveris', ['Süt, yumurta, ekmek her hafta.', 'Deterjan ayda bir; mavi kapaklı olanı alıyoruz.']);
    g('Elif\'in özel notu', 'genel', ['Bu rehberi yalnız Elif görür.'], vis: GuideVisibility.private, by: elif);

    TaskItem t(String title, int dayOffset, String? who, {Recurrence rec = Recurrence.once, String? guideId, List<int> weekdays = const [], TaskStatus status = TaskStatus.open}) {
      final id = _uuid.v4();
      final s = TaskSeries(id: _uuid.v4(), title: title, recurrence: rec, weekdays: weekdays, assigneeId: who, guideId: guideId, startsOn: today.add(Duration(days: dayOffset)));
      final item = TaskItem(id: id, series: s, dueOn: today.add(Duration(days: dayOffset)), assigneeId: who, status: status);
      _tasks[id] = item;
      return item;
    }

    t('Pamuk\'u besle', 0, me, rec: Recurrence.daily, guideId: pamuk.id);
    t('Kombi basıncını kontrol et', -2, me, guideId: kombi.id, rec: Recurrence.monthly);
    t('Çöpleri çıkar', 1, can, rec: Recurrence.weekdays, weekdays: [1, 4]);
    t('Faturaları öde', 4, elif, rec: Recurrence.monthly);
    t('Bitkileri sula', 2, elif, rec: Recurrence.weekly);
    _feedback.add(Feedback(id: _uuid.v4(), guideId: kombi.id, kind: 'unclear', note: 'Gri musluk hangisi, iki tane var.', createdAt: now.subtract(const Duration(days: 1)), authorId: can));
    _activity.addAll([
      Activity(summary: 'Elif bir rehberi güncelledi', kind: 'guide_updated', createdAt: now.subtract(const Duration(hours: 5)), actorId: elif),
      Activity(summary: 'Can bir işi tamamladı', kind: 'task_done', createdAt: now.subtract(const Duration(days: 1)), actorId: can),
    ]);
  }

  bool _canView(Guide g) =>
      !g.deleted && (g.createdBy == me || g.visibility == GuideVisibility.household || (g.visibility == GuideVisibility.selected && g.sharedWith.contains(me)));

  Never _noDemo() => throw const AppError('demo');

  @override
  Future<Profile> myProfile() async => const Profile(id: me, displayName: 'Sen', activeHouseholdId: householdId);
  @override
  Future<void> updateProfile({String? displayName, String? activeHouseholdId}) async {}
  @override
  Future<List<Household>> myHouseholds() async =>
      [Household(id: householdId, name: 'Örnek Yuva', timezone: 'Europe/Istanbul', ownerId: me, myRole: MemberRole.owner, color: _color)];
  String? _color;
  @override
  Future<void> setHouseholdColor(String householdId, String? color) async => _color = color;
  @override
  Future<String> createHousehold(String name, String timezone) async => _noDemo();
  @override
  Future<void> renameHousehold(String householdId, String name) async => _noDemo();
  @override
  Future<void> deleteHousehold(String householdId) async => _noDemo();

  @override
  Future<List<Member>> members(String householdId) async => List.of(_members);
  @override
  Future<String> createInvite(String householdId, MemberRole role, int maxUses, int days) async => 'ORNEK12345';
  @override
  Future<List<Invite>> invites(String householdId) async => [];
  @override
  Future<void> revokeInvite(String inviteId) async {}
  @override
  Future<({String householdName, int memberCount, MemberRole role, bool alreadyMember})> previewInvite(String code) async => _noDemo();
  @override
  Future<String> acceptInvite(String code) async => _noDemo();
  @override
  Future<void> setRole(String householdId, String userId, MemberRole role) async {
    final i = _members.indexWhere((m) => m.userId == userId);
    _members[i] = Member(userId: userId, name: _members[i].name, role: role);
  }

  @override
  Future<void> transferOwnership(String householdId, String userId) async => _noDemo();
  @override
  Future<({int openTasks, int privateGuides, int sharedGuides})> exitPreview(String householdId, String userId) async => (
        openTasks: _tasks.values.where((t) => t.assigneeId == userId && !t.isClosed).length,
        privateGuides: _guides.values.where((g) => g.createdBy == userId && g.visibility != GuideVisibility.household).length,
        sharedGuides: _guides.values.where((g) => g.createdBy == userId && g.visibility == GuideVisibility.household).length,
      );
  @override
  Future<void> removeMember(String householdId, String userId) async {
    if (userId == me) _noDemo();
    _members.removeWhere((m) => m.userId == userId);
    for (final t in _tasks.values.toList()) {
      if (t.assigneeId == userId && !t.isClosed) _tasks[t.id] = TaskItem(id: t.id, series: t.series, dueOn: t.dueOn, status: t.status);
    }
  }

  @override
  Future<List<Guide>> guides(String householdId, {bool includeArchived = false, bool trash = false}) async {
    final list = _guides.values.where((g) {
      if (trash) return g.deleted && g.createdBy == me;
      return _canView(g) && (includeArchived || !g.archived);
    }).toList()
      ..sort((a, b) => a.pinned != b.pinned ? (a.pinned ? -1 : 1) : b.updatedAt!.compareTo(a.updatedAt!));
    return list;
  }

  @override
  Future<Guide> guide(String guideId) async {
    final g = _guides[guideId];
    if (g == null || !_canView(g)) throw const AppError('not_found');
    return g;
  }

  @override
  Future<({String id, int version})> saveGuide(Guide guide, {int? expectedVersion}) async {
    final existing = _guides[guide.id];
    if (existing == null && _guides.values.where((g) => !g.deleted && !g.archived).length >= 50) throw const AppError('limit_guides');
    if (existing != null && expectedVersion != null && existing.version != expectedVersion) throw const AppError('version_conflict');
    final v = (existing?.version ?? 0) + 1;
    final saved = Guide(
      id: guide.id, householdId: householdId, title: guide.title, summary: guide.summary, category: guide.category, steps: guide.steps,
      locationHint: guide.locationHint, contactName: guide.contactName, contactPhone: guide.contactPhone, tags: guide.tags,
      visibility: guide.visibility, sharedWith: guide.sharedWith, pinned: existing?.pinned ?? false, version: v,
      createdBy: existing?.createdBy ?? me, updatedBy: me, updatedAt: DateTime.now(), verifiedAt: existing?.verifiedAt,
    );
    _guides[guide.id] = saved;
    (_versions[guide.id] ??= []).insert(0, GuideVersion(version: v, title: saved.title, steps: saved.steps, createdAt: DateTime.now(), editedBy: me));
    if (saved.visibility == GuideVisibility.household) {
      _activity.insert(0, Activity(summary: v == 1 ? 'Yeni rehber eklendi' : 'Rehber güncellendi', kind: 'guide', createdAt: DateTime.now(), actorId: me));
    }
    return (id: guide.id, version: v);
  }

  @override
  Future<void> setGuideFlags(String guideId, {bool? pinned, bool? archived, bool? deleted}) async {
    final g = _guides[guideId]!;
    _guides[guideId] = g.copyWith(pinned: pinned, archived: archived, deleted: deleted);
  }

  @override
  Future<void> verifyGuide(String guideId) async => _guides[guideId] = _guides[guideId]!.copyWith(verifiedAt: DateTime.now());
  @override
  Future<List<GuideVersion>> versions(String guideId) async => _versions[guideId] ?? [];
  @override
  Future<List<Attachment>> attachments(String guideId) async => [];
  @override
  Future<Attachment> uploadAttachment(String householdId, String guideId, Uint8List bytes, String mime, String filename) async => _noDemo();
  @override
  Future<String> signedUrl(Attachment a) async => _noDemo();
  @override
  Future<void> deleteAttachment(Attachment a) async {}

  @override
  Future<List<Feedback>> feedback(String guideId) async => _feedback.where((f) => f.guideId == guideId).toList();
  @override
  Future<void> submitFeedback(String guideId, String kind, String note, {String? stepId, String? trialId}) async =>
      _feedback.insert(0, Feedback(id: _uuid.v4(), guideId: guideId, kind: kind, note: note, createdAt: DateTime.now(), resolved: kind == 'completed', stepId: stepId, authorId: me));
  @override
  Future<void> resolveFeedback(String feedbackId) async {
    final i = _feedback.indexWhere((f) => f.id == feedbackId);
    final f = _feedback[i];
    _feedback[i] = Feedback(id: f.id, guideId: f.guideId, kind: f.kind, note: f.note, createdAt: f.createdAt, resolved: true, stepId: f.stepId, authorId: f.authorId);
  }

  @override
  Future<void> inviteTrial(String guideId, String testerId) async {}
  @override
  Future<List<TrialRequest>> myTrials(String householdId) async => [];
  @override
  Future<int> openFeedbackCount(String householdId) async => _feedback.where((f) => !f.resolved).length;
  @override
  Future<void> saveRehearsal(String householdId, String area, List<Map<String, String>> answers) async {}

  @override
  Future<List<TaskItem>> tasks(String householdId, {DateTime? from, DateTime? to}) async =>
      _tasks.values.toList()..sort((a, b) => a.dueOn.compareTo(b.dueOn));
  @override
  Future<TaskItem> task(String occurrenceId) async => _tasks[occurrenceId] ?? (throw const AppError('not_found'));
  @override
  Future<String> createTask(String householdId, TaskSeries series) async {
    final id = _uuid.v4();
    final s = TaskSeries(
      id: _uuid.v4(), title: series.title, description: series.description, recurrence: series.recurrence, weekdays: series.weekdays,
      monthDay: series.monthDay, dueTime: series.dueTime, priority: series.priority, assigneeId: series.assigneeId,
      backupId: series.backupId, guideId: series.guideId, remindMinutesBefore: series.remindMinutesBefore, startsOn: series.startsOn,
    );
    _tasks[id] = TaskItem(id: id, series: s, dueOn: s.startsOn, assigneeId: s.assigneeId);
    return id;
  }

  @override
  Future<void> updateTask(String occurrenceId, TaskSeries series, {required bool futureToo, DateTime? dueOn}) async {
    final t = _tasks[occurrenceId]!;
    _tasks[occurrenceId] = TaskItem(id: t.id, series: futureToo ? series : t.series, dueOn: dueOn ?? t.dueOn, status: t.status, assigneeId: series.assigneeId);
  }

  @override
  Future<void> completeTask(String occurrenceId) async {
    final t = _tasks[occurrenceId]!;
    if (t.status != TaskStatus.done) {
      _tasks[occurrenceId] = t.copyWith(status: TaskStatus.done, completedAt: DateTime.now());
      _activity.insert(0, Activity(summary: 'Bir iş tamamlandı', kind: 'task_done', createdAt: DateTime.now(), actorId: me));
    }
    final next = nextDue(t.series, t.dueOn);
    if (next != null && !_tasks.values.any((x) => x.series.id == t.series.id && dateOnly(x.dueOn) == next)) {
      final id = _uuid.v4();
      _tasks[id] = TaskItem(id: id, series: t.series, dueOn: next, assigneeId: t.series.assigneeId);
    }
  }

  @override
  Future<void> setTaskStatus(String occurrenceId, TaskStatus status) async {
    if (status == TaskStatus.done) return completeTask(occurrenceId);
    _tasks[occurrenceId] = _tasks[occurrenceId]!.copyWith(status: status);
  }

  @override
  Future<List<DoneTask>> doneInMonth(String householdId, DateTime month) async {
    final now = DateTime.now();
    final ago = (now.year - month.year) * 12 + now.month - month.month;
    if (ago > 2) return const [];
    List<DoneTask> times(String who, String title, int n) => [for (var i = 0; i < n; i++) (userId: who, title: title)];
    return [
      ...times(elif, 'Bitkileri sula', 4 - ago), ...times(elif, 'Yemek yap', 9 - 2 * ago), ...times(elif, 'Faturaları öde', 1),
      ...times(me, "Pamuk'u besle", 8 - ago), ...times(me, 'Market', 3),
      ...times(can, 'Çöpleri çıkar', 6 - ago), ...times(can, 'Bulaşık', 2),
      if (ago == 0) for (final t in _tasks.values) if (t.status == TaskStatus.done) (userId: me, title: t.series.title),
    ];
  }

  @override
  Future<void> setTaskOrder(String householdId, List<String> seriesIds) async {
    _tasks.updateAll((_, t) {
      final i = seriesIds.indexOf(t.series.id);
      return i < 0 ? t : t.copyWith(series: t.series.withOrder(i + 1));
    });
  }

  @override
  Future<({String? guideId, bool recipientCanView, bool callerCanShare})?> handoverAccessCheck(String occurrenceId, String toUser) async {
    final gid = _tasks[occurrenceId]?.series.guideId;
    if (gid == null) return null;
    final g = _guides[gid]!;
    final can = g.createdBy == toUser || g.visibility == GuideVisibility.household || g.sharedWith.contains(toUser);
    return (guideId: gid, recipientCanView: can, callerCanShare: g.createdBy == me);
  }

  @override
  Future<void> requestHandover(String occurrenceId, String toUser, String note, {bool shareGuide = false}) async {
    final t = _tasks[occurrenceId]!;
    if (t.isClosed) throw const AppError('task_closed');
    _handovers.add(Handover(id: _uuid.v4(), occurrenceId: occurrenceId, fromUser: me, toUser: toUser, note: note, status: 'accepted', taskTitle: t.series.title, createdAt: DateTime.now()));
    _tasks[occurrenceId] = t.copyWith(assigneeId: toUser);
    _activity.insert(0, Activity(summary: 'Bir iş devredildi', kind: 'handover', createdAt: DateTime.now(), actorId: me));
  }

  @override
  Future<void> respondHandover(String handoverId, bool accept) async {
    final i = _handovers.indexWhere((h) => h.id == handoverId);
    final h = _handovers[i];
    if (h.status != 'pending') throw const AppError('handover_resolved');
    _handovers[i] = Handover(id: h.id, occurrenceId: h.occurrenceId, fromUser: h.fromUser, toUser: h.toUser, note: h.note, status: accept ? 'accepted' : 'rejected', taskTitle: h.taskTitle, createdAt: h.createdAt);
    if (accept) _tasks[h.occurrenceId] = _tasks[h.occurrenceId]!.copyWith(assigneeId: h.toUser);
    _activity.insert(0, Activity(summary: accept ? 'Bir iş devralındı' : 'Bir devir isteği reddedildi', kind: 'handover', createdAt: DateTime.now(), actorId: me));
  }

  @override
  Future<void> cancelHandover(String handoverId) async => _handovers.removeWhere((h) => h.id == handoverId);
  @override
  Future<List<Handover>> handovers(String householdId) async => _handovers.where((h) => h.status == 'pending').toList();
  @override
  Future<List<Activity>> activity(String householdId) async => _activity.take(10).toList();

  @override
  Future<PlanInfo> planInfo(String householdId) async => PlanInfo(
      plan: 'free', maxMembers: 8, maxGuides: 100, transcriptionSeconds: 900, aiOps: 30,
      activeGuides: _guides.values.where((g) => !g.deleted && !g.archived).length, memberCount: _members.length);
  @override
  Future<void> attachSubscription(String householdId) async => _noDemo();

  // Örnek yuvada gerçek transkripsiyon/yapay zekâ yoktur; sahte sonuç gösterilmez.
  @override
  Future<String> transcribe(String householdId, Uint8List audio, int durationSec, String idempotencyKey) async => _noDemo();
  @override
  Future<Map<String, dynamic>> draftGuide(String householdId, String transcript, String idempotencyKey) async => _noDemo();

  @override
  Future<Map<String, dynamic>> notificationPrefs() async => {'task_reminders': true, 'handovers': true, 'assignments': true, 'trials': true, 'feedback': true, 'quiet_start': '22:00', 'quiet_end': '08:00'};
  @override
  Future<void> saveNotificationPrefs(Map<String, dynamic> prefs) async {}
  @override
  Future<void> registerDevice(String token, String platform) async {}

  @override
  Future<Map<String, dynamic>> exportData() async => _noDemo();
  @override
  Future<List<({String id, String name, int members})>> deletionBlockers() async => [];
  @override
  Future<void> deleteAccount({List<String> deleteHouseholds = const []}) async => _noDemo();

  /// Arama yardımcısı (gerçek modda sunucu tarafı tr_fold kullanılır).
  static bool matches(Guide g, String q) =>
      q.trim().isEmpty || trContains('${g.title} ${g.summary} ${g.tags.join(' ')} ${g.steps.join(' ')}', q);
}
