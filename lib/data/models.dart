// Uygulama veri modelleri. Supabase satırlarıyla birebir alan adları kullanır.

enum MemberRole { owner, admin, member }

enum GuideVisibility { private, household, selected }

enum TaskStatus { open, inProgress, done, cancelled }

enum Recurrence { once, daily, weekdays, weekly, monthly }

T _enum<T extends Enum>(List<T> values, String? raw, T fallback) {
  final key = (raw ?? '').replaceAll('_', '').toLowerCase();
  for (final v in values) {
    if (v.name.toLowerCase() == key) return v;
  }
  return fallback;
}

String enumWire(Enum e) => switch (e) {
      TaskStatus.inProgress => 'in_progress',
      _ => e.name,
    };

DateTime? _dt(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class Profile {
  const Profile({required this.id, required this.displayName, this.activeHouseholdId});
  final String id;
  final String displayName;
  final String? activeHouseholdId;

  factory Profile.fromJson(Map<String, dynamic> j) =>
      Profile(id: j['id'], displayName: j['display_name'] ?? '', activeHouseholdId: j['active_household_id']);
}

class Household {
  const Household({required this.id, required this.name, required this.timezone, required this.ownerId, this.myRole = MemberRole.member, this.plan = 'free', this.color});
  final String id;
  final String name;
  final String timezone;
  final String ownerId;
  final MemberRole myRole;
  final String plan;

  /// Seçilen yuva rengi; yalnız aile planında uygulanır, null varsayılan.
  final String? color;

  bool get isFamily => plan == 'family';
  bool get canManage => myRole != MemberRole.member;

  factory Household.fromJson(Map<String, dynamic> j, {MemberRole role = MemberRole.member, String plan = 'free'}) => Household(
        id: j['id'], name: j['name'], timezone: j['timezone'] ?? 'Europe/Istanbul', ownerId: j['owner_id'], myRole: role, plan: plan, color: j['color']);
}

/// Aylık özet için tamamlanmış iş: kim, hangi iş.
typedef DoneTask = ({String? userId, String title});

class Member {
  const Member({required this.userId, required this.name, required this.role});
  final String userId;
  final String name;
  final MemberRole role;

  factory Member.fromJson(Map<String, dynamic> j) => Member(
        userId: j['user_id'],
        name: (j['profiles']?['display_name'] as String?)?.trim().isNotEmpty == true ? j['profiles']['display_name'] : 'Üye',
        role: _enum(MemberRole.values, j['role'], MemberRole.member),
      );
}

class Invite {
  const Invite({required this.id, required this.hint, required this.role, required this.maxUses, required this.useCount, required this.expiresAt, this.revokedAt});
  final String id, hint;
  final MemberRole role;
  final int maxUses, useCount;
  final DateTime expiresAt;
  final DateTime? revokedAt;

  bool get active => revokedAt == null && expiresAt.isAfter(DateTime.now()) && useCount < maxUses;

  factory Invite.fromJson(Map<String, dynamic> j) => Invite(
        id: j['id'], hint: j['code_hint'], role: _enum(MemberRole.values, j['role'], MemberRole.member),
        maxUses: j['max_uses'], useCount: j['use_count'], expiresAt: _dt(j['expires_at'])!, revokedAt: _dt(j['revoked_at']));
}

class Guide {
  const Guide({
    required this.id,
    required this.householdId,
    required this.title,
    this.summary = '',
    this.category = 'genel',
    this.steps = const [],
    this.stepIds = const [],
    this.locationHint = '',
    this.contactName = '',
    this.contactPhone = '',
    this.tags = const [],
    this.visibility = GuideVisibility.household,
    this.sharedWith = const [],
    this.pinned = false,
    this.archived = false,
    this.deleted = false,
    this.version = 1,
    this.createdBy,
    this.updatedBy,
    this.updatedAt,
    this.verifiedAt,
  });

  final String id, householdId, title, summary, category, locationHint, contactName, contactPhone;
  final List<String> steps, stepIds, tags, sharedWith;
  final GuideVisibility visibility;
  final bool pinned, archived, deleted;
  final int version;
  final String? createdBy, updatedBy;
  final DateTime? updatedAt, verifiedAt;

  factory Guide.fromJson(Map<String, dynamic> j) {
    final rawSteps = (j['guide_steps'] as List? ?? [])..sort((a, b) => (a['position'] as int).compareTo(b['position'] as int));
    return Guide(
      id: j['id'],
      householdId: j['household_id'],
      title: j['title'],
      summary: j['summary'] ?? '',
      category: j['category'] ?? 'genel',
      steps: [for (final s in rawSteps) s['body'] as String],
      stepIds: [for (final s in rawSteps) s['id'] as String],
      locationHint: j['location_hint'] ?? '',
      contactName: j['contact_name'] ?? '',
      contactPhone: j['contact_phone'] ?? '',
      tags: List<String>.from(j['tags'] ?? const []),
      visibility: _enum(GuideVisibility.values, j['visibility'], GuideVisibility.household),
      sharedWith: [for (final s in (j['guide_shares'] as List? ?? [])) s['user_id'] as String],
      pinned: j['pinned'] ?? false,
      archived: j['archived_at'] != null,
      deleted: j['deleted_at'] != null,
      version: j['version'] ?? 1,
      createdBy: j['created_by'],
      updatedBy: j['updated_by'],
      updatedAt: _dt(j['updated_at']),
      verifiedAt: _dt(j['verified_at']),
    );
  }

  /// Önbellek ve save_guide RPC'si için.
  Map<String, dynamic> toJson() => {
        'id': id,
        'household_id': householdId,
        'title': title,
        'summary': summary,
        'category': category,
        'location_hint': locationHint,
        'contact_name': contactName,
        'contact_phone': contactPhone,
        'tags': tags,
        'visibility': visibility.name,
        'shared_with': sharedWith,
        'steps': steps,
        'pinned': pinned,
        'version': version,
        'created_by': createdBy,
        'updated_by': updatedBy,
        'updated_at': updatedAt?.toUtc().toIso8601String(),
        'verified_at': verifiedAt?.toUtc().toIso8601String(),
        'guide_steps': [for (var i = 0; i < steps.length; i++) {'id': i < stepIds.length ? stepIds[i] : 's$i', 'position': i + 1, 'body': steps[i]}],
        'guide_shares': [for (final u in sharedWith) {'user_id': u}],
      };

  Guide copyWith({
    String? title, String? summary, String? category, List<String>? steps, String? locationHint,
    String? contactName, String? contactPhone, List<String>? tags, GuideVisibility? visibility,
    List<String>? sharedWith, bool? pinned, bool? archived, bool? deleted, int? version,
    DateTime? verifiedAt, String? updatedBy, DateTime? updatedAt,
  }) =>
      Guide(
        id: id, householdId: householdId, title: title ?? this.title, summary: summary ?? this.summary,
        category: category ?? this.category, steps: steps ?? this.steps, stepIds: steps == null ? stepIds : const [],
        locationHint: locationHint ?? this.locationHint, contactName: contactName ?? this.contactName,
        contactPhone: contactPhone ?? this.contactPhone, tags: tags ?? this.tags, visibility: visibility ?? this.visibility,
        sharedWith: sharedWith ?? this.sharedWith, pinned: pinned ?? this.pinned, archived: archived ?? this.archived,
        deleted: deleted ?? this.deleted, version: version ?? this.version, createdBy: createdBy,
        updatedBy: updatedBy ?? this.updatedBy, updatedAt: updatedAt ?? this.updatedAt, verifiedAt: verifiedAt ?? this.verifiedAt,
      );
}

class GuideVersion {
  const GuideVersion({required this.version, required this.title, required this.steps, required this.createdAt, this.editedBy});
  final int version;
  final String title;
  final List<String> steps;
  final DateTime createdAt;
  final String? editedBy;

  factory GuideVersion.fromJson(Map<String, dynamic> j) => GuideVersion(
        version: j['version'], title: j['snapshot']['title'] ?? '', steps: List<String>.from(j['snapshot']['steps'] ?? []),
        createdAt: _dt(j['created_at'])!, editedBy: j['edited_by']);
}

class Attachment {
  const Attachment({required this.id, required this.path, required this.mime, required this.size});
  final String id, path, mime;
  final int size;
  bool get isPdf => mime == 'application/pdf';

  factory Attachment.fromJson(Map<String, dynamic> j) =>
      Attachment(id: j['id'], path: j['storage_path'], mime: j['mime_type'], size: j['size_bytes']);
}

class Feedback {
  const Feedback({required this.id, required this.guideId, required this.kind, required this.note, required this.createdAt, this.resolved = false, this.stepId, this.authorId});
  final String id, guideId, kind, note;
  final DateTime createdAt;
  final bool resolved;
  final String? stepId, authorId;

  String get label => switch (kind) {
        'completed' => 'Tamamlayabildi',
        'missing_step' => 'Bir adım eksik',
        _ => 'Bir yeri anlayamadı',
      };

  factory Feedback.fromJson(Map<String, dynamic> j) => Feedback(
        id: j['id'], guideId: j['guide_id'], kind: j['kind'], note: j['note'] ?? '', createdAt: _dt(j['created_at'])!,
        resolved: j['resolved_at'] != null, stepId: j['step_id'], authorId: j['author_id']);
}

class TaskSeries {
  const TaskSeries({
    required this.id,
    required this.title,
    this.description = '',
    this.recurrence = Recurrence.once,
    this.weekdays = const [],
    this.monthDay,
    this.dueTime,
    this.priority = 1,
    this.assigneeId,
    this.backupId,
    this.guideId,
    this.remindMinutesBefore,
    required this.startsOn,
    this.sortOrder,
  });

  final String id, title, description;
  final Recurrence recurrence;
  final List<int> weekdays; // 1=Pzt..7=Paz
  final int? monthDay;
  final String? dueTime; // HH:mm
  final int priority;
  final String? assigneeId, backupId, guideId;
  final int? remindMinutesBefore;
  final DateTime startsOn;

  /// Ailenin ortak sırası; hiç sıralanmadıysa null.
  final int? sortOrder;

  TaskSeries withOrder(int order) => TaskSeries(
        id: id, title: title, description: description, recurrence: recurrence, weekdays: weekdays, monthDay: monthDay,
        dueTime: dueTime, priority: priority, assigneeId: assigneeId, backupId: backupId, guideId: guideId,
        remindMinutesBefore: remindMinutesBefore, startsOn: startsOn, sortOrder: order);

  factory TaskSeries.fromJson(Map<String, dynamic> j) => TaskSeries(
        id: j['id'], title: j['title'], description: j['description'] ?? '',
        recurrence: _enum(Recurrence.values, j['recurrence'], Recurrence.once),
        weekdays: List<int>.from(j['weekdays'] ?? const []), monthDay: j['month_day'],
        dueTime: (j['due_time'] as String?)?.substring(0, 5), priority: j['priority'] ?? 1,
        assigneeId: j['assignee_id'], backupId: j['backup_id'], guideId: j['guide_id'],
        remindMinutesBefore: j['remind_minutes_before'], startsOn: DateTime.parse(j['starts_on']), sortOrder: j['sort_order']);

  Map<String, dynamic> toJson() => {
        'id': id, 'title': title, 'description': description, 'recurrence': recurrence.name,
        'weekdays': weekdays, 'month_day': monthDay, 'due_time': dueTime, 'priority': priority,
        'assignee_id': assigneeId, 'backup_id': backupId, 'guide_id': guideId,
        'remind_minutes_before': remindMinutesBefore, 'starts_on': isoDate(startsOn),
      };
}

class TaskItem {
  const TaskItem({
    required this.id,
    required this.series,
    required this.dueOn,
    this.status = TaskStatus.open,
    this.assigneeId,
    this.completedAt,
    this.pendingSync = false,
  });

  final String id;
  final TaskSeries series;
  final DateTime dueOn;
  final TaskStatus status;
  final String? assigneeId;
  final DateTime? completedAt;
  final bool pendingSync;

  bool get isClosed => status == TaskStatus.done || status == TaskStatus.cancelled;
  bool isOverdue(DateTime today) => !isClosed && dueOn.isBefore(dateOnly(today));
  bool isToday(DateTime today) => dateOnly(dueOn) == dateOnly(today);

  /// Bugün tamamlandı mı? Biten iş gün sonuna kadar listede kalır.
  /// Gönderilmeyi bekleyen tamamlamanın saati henüz yoktur, bugün sayılır.
  bool doneToday(DateTime today) =>
      status == TaskStatus.done && (completedAt == null ? pendingSync : dateOnly(completedAt!) == dateOnly(today));

  factory TaskItem.fromJson(Map<String, dynamic> j) => TaskItem(
        id: j['id'], series: TaskSeries.fromJson(j['task_series']), dueOn: DateTime.parse(j['due_on']),
        status: _enum(TaskStatus.values, j['status'], TaskStatus.open), assigneeId: j['assignee_id'],
        completedAt: _dt(j['completed_at']));

  Map<String, dynamic> toJson() => {
        'id': id, 'task_series': series.toJson(), 'due_on': isoDate(dueOn), 'status': enumWire(status),
        'assignee_id': assigneeId, 'completed_at': completedAt?.toUtc().toIso8601String(),
      };

  TaskItem copyWith({TaskSeries? series, TaskStatus? status, String? assigneeId, bool? pendingSync, DateTime? completedAt}) => TaskItem(
        id: id, series: series ?? this.series, dueOn: dueOn, status: status ?? this.status, assigneeId: assigneeId ?? this.assigneeId,
        completedAt: completedAt ?? this.completedAt, pendingSync: pendingSync ?? this.pendingSync);
}

class Handover {
  const Handover({required this.id, required this.occurrenceId, required this.fromUser, required this.toUser, required this.note, required this.status, required this.taskTitle, required this.createdAt});
  final String id, occurrenceId, toUser, note, status, taskTitle;
  final String? fromUser;
  final DateTime createdAt;

  factory Handover.fromJson(Map<String, dynamic> j) => Handover(
        id: j['id'], occurrenceId: j['occurrence_id'], fromUser: j['from_user'], toUser: j['to_user'], note: j['note'] ?? '',
        status: j['status'], taskTitle: j['task_occurrences']?['task_series']?['title'] ?? 'İş', createdAt: _dt(j['created_at'])!);
}

class Activity {
  const Activity({required this.summary, required this.kind, required this.createdAt, this.actorId});
  final String summary, kind;
  final DateTime createdAt;
  final String? actorId;

  factory Activity.fromJson(Map<String, dynamic> j) =>
      Activity(summary: j['summary'], kind: j['kind'], createdAt: _dt(j['created_at'])!, actorId: j['actor_id']);
}

class TrialRequest {
  const TrialRequest({required this.id, required this.guideId, required this.guideTitle, required this.requestedBy});
  final String id, guideId, guideTitle;
  final String? requestedBy;

  factory TrialRequest.fromJson(Map<String, dynamic> j) =>
      TrialRequest(id: j['id'], guideId: j['guide_id'], guideTitle: j['guides']?['title'] ?? 'Rehber', requestedBy: j['requested_by']);
}

class PlanInfo {
  const PlanInfo({required this.plan, required this.maxMembers, required this.maxGuides, required this.transcriptionSeconds, required this.aiOps, this.usedAi = 0, this.usedSeconds = 0, this.activeGuides = 0, this.memberCount = 0});
  final String plan;
  final int maxMembers, maxGuides, transcriptionSeconds, aiOps, usedAi, usedSeconds, activeGuides, memberCount;
  bool get isFamily => plan == 'family';
}
