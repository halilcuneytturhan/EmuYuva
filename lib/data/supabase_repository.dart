import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../core/errors.dart';
import 'local_store.dart';
import 'models.dart';
import 'repository.dart';

const _guideSelect = '*, guide_steps(id, position, body), guide_shares(user_id)';
const _taskSelect = '*, task_series(*)';

/// Supabase'e bağlı gerçek depo. Yetki kontrolleri sunucuda (RLS + RPC);
/// burada yalnız çağrılar, önbellek ve çevrimdışı kuyruk vardır.
class SupabaseRepository implements YuvaRepository {
  SupabaseRepository(this.client, this.local);

  final SupabaseClient client;
  final LocalStore local;
  static const _uuid = Uuid();

  @override
  bool get isDemo => false;

  @override
  String? get currentUserId => client.auth.currentUser?.id;

  String get _uid => currentUserId ?? (throw const AppError('session_expired'));

  Future<T> _run<T>(Future<T> Function() f) async {
    try {
      return await f();
    } catch (e) {
      throw AppError.from(e);
    }
  }

  // ---------------------------------------------------------------- profil
  @override
  Future<Profile> myProfile() => _run(() async {
        final row = await client.from('profiles').select().eq('id', _uid).single();
        return Profile.fromJson(row);
      });

  @override
  Future<void> updateProfile({String? displayName, String? activeHouseholdId}) => _run(() async {
        await client.from('profiles').update({
          'display_name': ?displayName,
          'active_household_id': ?activeHouseholdId,
        }).eq('id', _uid);
      });

  @override
  Future<List<Household>> myHouseholds() async {
    try {
      final rows = await client.from('household_members').select('role, households(*)').eq('user_id', _uid);
      final list = <Household>[];
      for (final r in rows) {
        final h = r['households'];
        if (h == null || h['deleting_at'] != null) continue;
        final plan = await client.rpc('household_plan', params: {'h': h['id']}) as String;
        list.add(Household.fromJson(h, role: MemberRole.values.byName(r['role']), plan: plan));
      }
      await local.put(_uid, '_', 'households', [for (final h in list) {'id': h.id, 'name': h.name, 'timezone': h.timezone, 'owner_id': h.ownerId, 'role': h.myRole.name, 'plan': h.plan, 'color': h.color}]);
      // Erişimi kalkmış yuvaların yerel verisini temizle
      final ids = list.map((h) => h.id).toSet();
      for (final cached in await local.cachedHouseholds(_uid)) {
        if (cached != '_' && !ids.contains(cached)) await local.purgeHousehold(_uid, cached);
      }
      return list;
    } catch (e) {
      final err = AppError.from(e);
      if (err.isOffline) {
        final cached = await local.get<List<dynamic>>(_uid, 'households');
        if (cached != null) {
          return [for (final h in cached) Household.fromJson(Map<String, dynamic>.from(h), role: MemberRole.values.byName(h['role']), plan: h['plan'])];
        }
      }
      throw err;
    }
  }

  @override
  Future<String> createHousehold(String name, String timezone) =>
      _run(() async => await client.rpc('create_household', params: {'p_name': name, 'p_timezone': timezone}) as String);

  @override
  Future<void> renameHousehold(String householdId, String name) =>
      _run(() async => client.from('households').update({'name': name}).eq('id', householdId));

  @override
  Future<void> setHouseholdColor(String householdId, String? color) =>
      _run(() async => client.from('households').update({'color': color}).eq('id', householdId));

  @override
  Future<void> deleteHousehold(String householdId) => _run(() async {
        await client.rpc('delete_household', params: {'p_household': householdId});
        await local.purgeHousehold(_uid, householdId);
      });

  // ---------------------------------------------------------------- üyeler
  @override
  Future<List<Member>> members(String householdId) => _run(() async {
        final rows = await client.from('household_members').select('user_id, role, profiles(display_name)').eq('household_id', householdId).order('joined_at');
        return [for (final r in rows) Member.fromJson(r)];
      });

  @override
  Future<String> createInvite(String householdId, MemberRole role, int maxUses, int days) => _run(() async =>
      await client.rpc('create_invite', params: {'p_household': householdId, 'p_role': role.name, 'p_max_uses': maxUses, 'p_days': days}) as String);

  @override
  Future<List<Invite>> invites(String householdId) => _run(() async {
        final rows = await client.from('invites').select().eq('household_id', householdId).order('created_at', ascending: false);
        return [for (final r in rows) Invite.fromJson(r)];
      });

  @override
  Future<void> revokeInvite(String inviteId) => _run(() async => client.rpc('revoke_invite', params: {'p_invite': inviteId}));

  @override
  Future<({String householdName, int memberCount, MemberRole role, bool alreadyMember})> previewInvite(String code) => _run(() async {
        final rows = await client.rpc('preview_invite', params: {'p_code': code}) as List;
        if (rows.isEmpty) throw const AppError('invite_invalid');
        final r = rows.first;
        return (householdName: r['household_name'] as String, memberCount: r['member_count'] as int, role: MemberRole.values.byName(r['role']), alreadyMember: r['already_member'] as bool);
      });

  @override
  Future<String> acceptInvite(String code) => _run(() async => await client.rpc('accept_invite', params: {'p_code': code}) as String);

  @override
  Future<void> setRole(String householdId, String userId, MemberRole role) =>
      _run(() async => client.rpc('set_member_role', params: {'p_household': householdId, 'p_user': userId, 'p_role': role.name}));

  @override
  Future<void> transferOwnership(String householdId, String userId) =>
      _run(() async => client.rpc('transfer_ownership', params: {'p_household': householdId, 'p_new_owner': userId}));

  @override
  Future<({int openTasks, int privateGuides, int sharedGuides})> exitPreview(String householdId, String userId) => _run(() async {
        final rows = await client.rpc('member_exit_preview', params: {'p_household': householdId, 'p_user': userId}) as List;
        final r = rows.first;
        return (openTasks: r['open_tasks'] as int, privateGuides: r['private_guides'] as int, sharedGuides: r['shared_guides'] as int);
      });

  @override
  Future<void> removeMember(String householdId, String userId) => _run(() async {
        await client.rpc('remove_member', params: {'p_household': householdId, 'p_user': userId});
        if (userId == _uid) await local.purgeHousehold(_uid, householdId);
      });

  // ---------------------------------------------------------------- rehberler
  @override
  Future<List<Guide>> guides(String householdId, {bool includeArchived = false, bool trash = false}) async {
    final key = 'guides:$householdId:${trash ? 'trash' : includeArchived ? 'all' : 'active'}';
    try {
      var q = client.from('guides').select(_guideSelect).eq('household_id', householdId);
      q = trash ? q.not('deleted_at', 'is', null) : q.isFilter('deleted_at', null);
      if (!includeArchived && !trash) q = q.isFilter('archived_at', null);
      final rows = await q.order('pinned', ascending: false).order('updated_at', ascending: false);
      final list = [for (final r in rows) Guide.fromJson(r)];
      await local.put(_uid, householdId, key, rows);
      return list;
    } catch (e) {
      final err = AppError.from(e);
      if (err.isOffline) {
        final cached = await local.get<List<dynamic>>(_uid, key);
        if (cached != null) return [for (final r in cached) Guide.fromJson(Map<String, dynamic>.from(r))];
      }
      throw err;
    }
  }

  @override
  Future<Guide> guide(String guideId) async {
    try {
      final row = await client.from('guides').select(_guideSelect).eq('id', guideId).maybeSingle();
      if (row == null) {
        await local.remove(_uid, 'guide:$guideId');
        throw const AppError('not_found');
      }
      await local.put(_uid, row['household_id'], 'guide:$guideId', row);
      await local.trimRecent(_uid);
      return Guide.fromJson(row);
    } catch (e) {
      final err = AppError.from(e);
      if (err.isOffline) {
        final cached = await local.get<Map<String, dynamic>>(_uid, 'guide:$guideId');
        if (cached != null) return Guide.fromJson(cached);
      }
      throw err;
    }
  }

  Future<void> setOffline(Guide g, bool keep) => local.put(_uid, g.householdId, 'guide:${g.id}', g.toJson(), keepOffline: keep);
  Future<bool> isOffline(String guideId) => local.isOffline(_uid, 'guide:$guideId');

  Map<String, dynamic> _guidePayload(Guide g) => {
        'id': g.id, 'household_id': g.householdId, 'title': g.title, 'summary': g.summary, 'category': g.category,
        'location_hint': g.locationHint, 'contact_name': g.contactName, 'contact_phone': g.contactPhone,
        'tags': g.tags, 'visibility': g.visibility.name, 'shared_with': g.sharedWith, 'steps': g.steps,
      };

  @override
  Future<({String id, int version})> saveGuide(Guide g, {int? expectedVersion}) async {
    final payload = _guidePayload(g);
    try {
      final res = await client.rpc('save_guide', params: {'p_guide': payload, 'p_expected_version': expectedVersion});
      return (id: res['id'] as String, version: res['version'] as int);
    } catch (e) {
      final err = AppError.from(e);
      if (err.isOffline) {
        // Çevrimdışı: kuyruğa al; sürüm kontrolü bağlantı gelince yapılır.
        await local.enqueue('guide:${g.id}', _uid, g.householdId, 'save_guide', {'guide': payload, 'expected': expectedVersion});
        await local.put(_uid, g.householdId, 'guide:${g.id}', g.toJson());
      }
      throw err;
    }
  }

  @override
  Future<void> setGuideFlags(String guideId, {bool? pinned, bool? archived, bool? deleted}) =>
      _run(() async => client.rpc('set_guide_flags', params: {'p_guide': guideId, 'p_pinned': pinned, 'p_archived': archived, 'p_deleted': deleted}));

  @override
  Future<void> verifyGuide(String guideId) => _run(() async => client.rpc('verify_guide', params: {'p_guide': guideId}));

  @override
  Future<List<GuideVersion>> versions(String guideId) => _run(() async {
        final rows = await client.from('guide_versions').select().eq('guide_id', guideId).order('version', ascending: false);
        return [for (final r in rows) GuideVersion.fromJson(r)];
      });

  @override
  Future<List<Attachment>> attachments(String guideId) => _run(() async {
        final rows = await client.from('attachments').select().eq('guide_id', guideId).eq('status', 'ready').order('created_at');
        return [for (final r in rows) Attachment.fromJson(r)];
      });

  @override
  Future<Attachment> uploadAttachment(String householdId, String guideId, Uint8List bytes, String mime, String filename) => _run(() async {
        const allowed = {'image/jpeg', 'image/png', 'image/webp', 'image/heic', 'application/pdf'};
        if (!allowed.contains(mime)) throw const AppError('file_type');
        if (bytes.length > 15 * 1024 * 1024) throw const AppError('file_too_large');
        if (!_magicMatches(bytes, mime)) throw const AppError('file_type');
        final id = _uuid.v4();
        final safeName = filename.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
        final path = '$householdId/$id/$safeName';
        await client.from('attachments').insert({
          'id': id, 'household_id': householdId, 'guide_id': guideId, 'storage_path': path,
          'mime_type': mime, 'size_bytes': bytes.length, 'uploaded_by': _uid,
        });
        try {
          await client.storage.from('attachments').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime));
          await client.from('attachments').update({'status': 'ready'}).eq('id', id);
        } catch (e) {
          await client.from('attachments').update({'status': 'failed'}).eq('id', id);
          rethrow;
        }
        return Attachment(id: id, path: path, mime: mime, size: bytes.length);
      });

  /// İçeriğin ilk baytları beyan edilen türle uyuşuyor mu?
  static bool _magicMatches(Uint8List b, String mime) {
    bool starts(List<int> sig) => b.length >= sig.length && List.generate(sig.length, (i) => b[i] == sig[i]).every((x) => x);
    return switch (mime) {
      'image/jpeg' => starts([0xFF, 0xD8, 0xFF]),
      'image/png' => starts([0x89, 0x50, 0x4E, 0x47]),
      'application/pdf' => starts([0x25, 0x50, 0x44, 0x46]),
      'image/webp' => b.length > 12 && String.fromCharCodes(b.sublist(8, 12)) == 'WEBP',
      'image/heic' => b.length > 12 && String.fromCharCodes(b.sublist(4, 8)) == 'ftyp',
      _ => false,
    };
  }

  @override
  Future<String> signedUrl(Attachment a) =>
      _run(() async => client.storage.from('attachments').createSignedUrl(a.path, 300)); // 5 dk

  @override
  Future<void> deleteAttachment(Attachment a) => _run(() async {
        await client.storage.from('attachments').remove([a.path]);
        await client.from('attachments').delete().eq('id', a.id);
      });

  // ---------------------------------------------------------------- geri bildirim
  @override
  Future<List<Feedback>> feedback(String guideId) => _run(() async {
        final rows = await client.from('guide_feedback').select().eq('guide_id', guideId).order('created_at', ascending: false);
        return [for (final r in rows) Feedback.fromJson(r)];
      });

  @override
  Future<void> submitFeedback(String guideId, String kind, String note, {String? stepId, String? trialId}) => _run(() async =>
      client.rpc('submit_feedback', params: {'p_guide': guideId, 'p_kind': kind, 'p_note': note, 'p_step': stepId, 'p_trial': trialId}));

  @override
  Future<void> resolveFeedback(String feedbackId) => _run(() async => client.rpc('resolve_feedback', params: {'p_feedback': feedbackId}));

  @override
  Future<void> inviteTrial(String guideId, String testerId) =>
      _run(() async => client.rpc('invite_trial', params: {'p_guide': guideId, 'p_tester': testerId}));

  @override
  Future<List<TrialRequest>> myTrials(String householdId) => _run(() async {
        final rows = await client.from('trial_requests').select('*, guides(title)').eq('household_id', householdId).eq('tester_id', _uid).eq('status', 'pending');
        return [for (final r in rows) if (r['guides'] != null) TrialRequest.fromJson(r)];
      });

  @override
  Future<int> openFeedbackCount(String householdId) => _run(() async {
        final res = await client.from('guide_feedback').select('id').eq('household_id', householdId).isFilter('resolved_at', null).count(CountOption.exact);
        return res.count;
      });

  @override
  Future<void> saveRehearsal(String householdId, String area, List<Map<String, String>> answers) => _run(() async => client.from('rehearsals').insert({
        'household_id': householdId, 'area': area, 'answers': answers, 'created_by': _uid, 'completed_at': DateTime.now().toUtc().toIso8601String(),
      }));

  // ---------------------------------------------------------------- işler
  @override
  Future<List<TaskItem>> tasks(String householdId, {DateTime? from, DateTime? to}) async {
    final key = 'tasks:$householdId';
    try {
      var q = client.from('task_occurrences').select(_taskSelect).eq('household_id', householdId);
      if (from != null) q = q.gte('due_on', isoDate(from));
      if (to != null) q = q.lte('due_on', isoDate(to));
      final rows = await q.order('due_on').limit(500);
      await local.put(_uid, householdId, key, rows);
      return await _withPending([for (final r in rows) TaskItem.fromJson(r)]);
    } catch (e) {
      final err = AppError.from(e);
      if (err.isOffline) {
        final cached = await local.get<List<dynamic>>(_uid, key);
        if (cached != null) return _withPending([for (final r in cached) TaskItem.fromJson(Map<String, dynamic>.from(r))]);
      }
      throw err;
    }
  }

  /// Kuyruktaki tamamlama işlemlerini listede iyimser olarak gösterir.
  Future<List<TaskItem>> _withPending(List<TaskItem> items) async {
    final ops = await local.pending(_uid);
    final done = {for (final o in ops) if (o.kind == 'complete_task') o.id.substring('complete:'.length)};
    return [for (final t in items) done.contains(t.id) ? t.copyWith(status: TaskStatus.done, pendingSync: true) : t];
  }

  @override
  Future<TaskItem> task(String occurrenceId) => _run(() async {
        final row = await client.from('task_occurrences').select(_taskSelect).eq('id', occurrenceId).maybeSingle();
        if (row == null) throw const AppError('not_found');
        return TaskItem.fromJson(row);
      });

  Map<String, dynamic> _seriesPayload(String householdId, TaskSeries s) => {
        'household_id': householdId, 'title': s.title, 'description': s.description, 'recurrence': s.recurrence.name,
        'weekdays': s.weekdays, 'month_day': s.monthDay, 'due_time': s.dueTime ?? '', 'priority': s.priority,
        'assignee_id': s.assigneeId ?? '', 'backup_id': s.backupId ?? '', 'guide_id': s.guideId ?? '',
        'remind_minutes_before': s.remindMinutesBefore?.toString() ?? '', 'starts_on': isoDate(s.startsOn),
      };

  @override
  Future<String> createTask(String householdId, TaskSeries series) =>
      _run(() async => await client.rpc('create_task', params: {'p': _seriesPayload(householdId, series)}) as String);

  @override
  Future<void> updateTask(String occurrenceId, TaskSeries series, {required bool futureToo, DateTime? dueOn}) => _run(() async {
        final p = _seriesPayload('', series)..remove('household_id');
        if (dueOn != null) p['due_on'] = isoDate(dueOn);
        await client.rpc('update_task', params: {'p_occurrence': occurrenceId, 'p': p, 'p_scope': futureToo ? 'future' : 'this'});
      });

  @override
  Future<void> completeTask(String occurrenceId) async {
    try {
      await client.rpc('complete_occurrence', params: {'p_occurrence': occurrenceId});
    } catch (e) {
      final err = AppError.from(e);
      if (err.isOffline) {
        // Tamamlama sunucuda idempotent; kuyruktan tekrar gönderilmesi güvenli.
        final cachedHousehold = await _householdOfCachedTask(occurrenceId);
        await local.enqueue('complete:$occurrenceId', _uid, cachedHousehold ?? '_', 'complete_task', {'occurrence': occurrenceId});
        return;
      }
      throw err;
    }
  }

  Future<String?> _householdOfCachedTask(String occurrenceId) async {
    final rows = await local.select(local.cacheEntries).get();
    for (final r in rows) {
      if (r.key.startsWith('tasks:') && r.payload.contains(occurrenceId)) return r.householdId;
    }
    return null;
  }

  @override
  Future<void> setTaskStatus(String occurrenceId, TaskStatus status) => _run(() async {
        // Tamamlama hâlâ sıradaysa sunucu bilmiyor; geri almak için sıradan çıkarmak yeter.
        final queued = 'complete:$occurrenceId';
        if (status == TaskStatus.open && (await local.pending(_uid)).any((o) => o.id == queued)) return local.removeOp(queued);
        await client.rpc('set_occurrence_status', params: {'p_occurrence': occurrenceId, 'p_status': enumWire(status)});
      });

  @override
  Future<List<DoneTask>> doneInMonth(String householdId, DateTime month) => _run(() async {
        final rows = await client
            .from('task_occurrences')
            .select('completed_by, task_series(title)')
            .eq('household_id', householdId)
            .eq('status', 'done')
            .gte('completed_at', DateTime(month.year, month.month).toUtc().toIso8601String())
            .lt('completed_at', DateTime(month.year, month.month + 1).toUtc().toIso8601String())
            .limit(1000);
        return [for (final r in rows) (userId: r['completed_by'] as String?, title: r['task_series']['title'] as String)];
      });

  @override
  Future<void> setTaskOrder(String householdId, List<String> seriesIds) =>
      _run(() async => client.rpc('set_task_order', params: {'p_household': householdId, 'p_series': seriesIds}));

  /// Bekleyen işlemleri gönderir. Sonuç: gönderilen sayısı.
  Future<int> flushPending() async {
    final uid = currentUserId;
    if (uid == null) return 0;
    var sent = 0;
    for (final op in await local.pending(uid)) {
      if (op.status == 'conflict') continue;
      try {
        final p = Map<String, dynamic>.from(jsonDecode(op.payload) as Map);
        switch (op.kind) {
          case 'complete_task':
            await client.rpc('complete_occurrence', params: {'p_occurrence': p['occurrence']});
          case 'save_guide':
            await client.rpc('save_guide', params: {'p_guide': p['guide'], 'p_expected_version': p['expected']});
        }
        await local.removeOp(op.id);
        sent++;
      } catch (e) {
        final err = AppError.from(e);
        if (err.isOffline) return sent;
        await local.bumpAttempt(op.id);
        if (err.isConflict) {
          await local.markOp(op.id, 'conflict', error: err.code);
        } else if (err.isForbidden || err.isNotFound || err.code == 'cancelled') {
          // Erişim kalktı / içerik silindi: tekrar denemenin anlamı yok.
          await local.markOp(op.id, 'failed', error: err.code);
        } else {
          await local.markOp(op.id, 'failed', error: err.code);
        }
      }
    }
    return sent;
  }

  // ---------------------------------------------------------------- devir
  @override
  Future<({String? guideId, bool recipientCanView, bool callerCanShare})?> handoverAccessCheck(String occurrenceId, String toUser) => _run(() async {
        final rows = await client.rpc('handover_access_check', params: {'p_occurrence': occurrenceId, 'p_to': toUser}) as List;
        if (rows.isEmpty) return null;
        final r = rows.first;
        return (guideId: r['guide_id'] as String?, recipientCanView: r['recipient_can_view'] as bool, callerCanShare: r['caller_can_share'] as bool);
      });

  @override
  Future<void> requestHandover(String occurrenceId, String toUser, String note, {bool shareGuide = false}) => _run(() async =>
      client.rpc('request_handover', params: {'p_occurrence': occurrenceId, 'p_to': toUser, 'p_note': note, 'p_share_guide': shareGuide}));

  @override
  Future<void> respondHandover(String handoverId, bool accept) =>
      _run(() async => client.rpc('respond_handover', params: {'p_handover': handoverId, 'p_accept': accept}));

  @override
  Future<void> cancelHandover(String handoverId) => _run(() async => client.rpc('cancel_handover', params: {'p_handover': handoverId}));

  @override
  Future<List<Handover>> handovers(String householdId) => _run(() async {
        final rows = await client.from('handovers').select('*, task_occurrences(task_series(title))').eq('household_id', householdId).eq('status', 'pending').order('created_at', ascending: false);
        return [for (final r in rows) Handover.fromJson(r)];
      });

  @override
  Future<List<Activity>> activity(String householdId) => _run(() async {
        final rows = await client.from('activity').select().eq('household_id', householdId).order('created_at', ascending: false).limit(15);
        return [for (final r in rows) Activity.fromJson(r)];
      });

  // ---------------------------------------------------------------- abonelik
  @override
  Future<PlanInfo> planInfo(String householdId) => _run(() async {
        final plan = await client.rpc('household_plan', params: {'h': householdId}) as String;
        final lim = await client.from('plan_limits').select().eq('plan', plan).single();
        final period = '${DateTime.now().toUtc().year}-${DateTime.now().toUtc().month.toString().padLeft(2, '0')}';
        final usage = await client.from('usage_counters').select().eq('household_id', householdId).eq('period', period);
        int used(String m) => usage.where((u) => u['metric'] == m).fold(0, (a, u) => a + (u['used'] as int));
        final guides = await client.from('guides').select('id').eq('household_id', householdId).isFilter('deleted_at', null).isFilter('archived_at', null).count(CountOption.exact);
        final members = await client.from('household_members').select('user_id').eq('household_id', householdId).count(CountOption.exact);
        return PlanInfo(
          plan: plan, maxMembers: lim['max_members'], maxGuides: lim['max_active_guides'],
          transcriptionSeconds: lim['transcription_seconds_month'], aiOps: lim['ai_ops_month'],
          usedAi: used('ai_ops'), usedSeconds: used('transcription_seconds'), activeGuides: guides.count, memberCount: members.count,
        );
      });

  @override
  Future<void> attachSubscription(String householdId) =>
      _run(() async => client.rpc('attach_subscription', params: {'p_household': householdId}));

  // ---------------------------------------------------------------- yapay zekâ
  Future<Map<String, dynamic>> _invokeAi(Map<String, dynamic> body) async {
    try {
      final res = await client.functions.invoke('ai-guide', body: body);
      return Map<String, dynamic>.from(res.data as Map);
    } on FunctionException catch (e) {
      final code = (e.details is Map ? e.details['error'] : null) as String? ?? 'ai_failed';
      throw AppError(code);
    } catch (e) {
      throw AppError.from(e);
    }
  }

  @override
  Future<String> transcribe(String householdId, Uint8List audio, int durationSec, String idempotencyKey) async {
    final path = '$_uid/$idempotencyKey.m4a';
    await _run(() async => client.storage.from('voice').uploadBinary(path, audio, fileOptions: const FileOptions(contentType: 'audio/mp4', upsert: true)));
    final res = await _invokeAi({'action': 'transcribe', 'household_id': householdId, 'audio_path': path, 'duration_sec': durationSec, 'idempotency_key': idempotencyKey});
    return (res['result']['transcript'] as String?) ?? '';
  }

  @override
  Future<Map<String, dynamic>> draftGuide(String householdId, String transcript, String idempotencyKey) async {
    final res = await _invokeAi({'action': 'draft', 'household_id': householdId, 'transcript': transcript, 'idempotency_key': idempotencyKey});
    return Map<String, dynamic>.from(res['result']);
  }

  // ---------------------------------------------------------------- bildirim
  @override
  Future<Map<String, dynamic>> notificationPrefs() => _run(() async {
        final row = await client.from('notification_prefs').select().eq('user_id', _uid).maybeSingle();
        return row ?? {'task_reminders': true, 'handovers': true, 'assignments': true, 'trials': true, 'feedback': true, 'quiet_start': '22:00', 'quiet_end': '08:00'};
      });

  @override
  Future<void> saveNotificationPrefs(Map<String, dynamic> prefs) =>
      _run(() async => client.from('notification_prefs').upsert({...prefs, 'user_id': _uid, 'updated_at': DateTime.now().toUtc().toIso8601String()}));

  @override
  Future<void> registerDevice(String token, String platform) =>
      _run(() async => client.from('devices').upsert({'user_id': _uid, 'push_token': token, 'platform': platform, 'updated_at': DateTime.now().toUtc().toIso8601String()}, onConflict: 'push_token'));

  // ---------------------------------------------------------------- hesap
  @override
  Future<Map<String, dynamic>> exportData() => _run(() async {
        // RLS yalnız erişilebilen kayıtları döndürür; başka üyelerin özel içerikleri dahil olmaz.
        final households = await myHouseholds();
        final out = <String, dynamic>{
          'exported_at': DateTime.now().toUtc().toIso8601String(),
          'profile': (await myProfile()).displayName,
          'households': [],
        };
        for (final h in households) {
          final guides = await client.from('guides').select('$_guideSelect, guide_versions(version, snapshot, created_at)').eq('household_id', h.id);
          final tasks = await client.from('task_occurrences').select(_taskSelect).eq('household_id', h.id);
          final fb = await client.from('guide_feedback').select().eq('household_id', h.id);
          (out['households'] as List).add({'name': h.name, 'role': h.myRole.name, 'guides': guides, 'tasks': tasks, 'feedback': fb});
        }
        return out;
      });

  @override
  Future<List<({String id, String name, int members})>> deletionBlockers() => _run(() async {
        final rows = await client.rpc('account_deletion_blockers') as List;
        return [for (final r in rows) (id: r['household_id'] as String, name: r['household_name'] as String, members: r['member_count'] as int)];
      });

  @override
  Future<void> deleteAccount({List<String> deleteHouseholds = const []}) => _run(() async {
        try {
          await client.functions.invoke('delete-account', body: {'delete_households': deleteHouseholds});
        } on FunctionException catch (e) {
          throw AppError((e.details is Map ? e.details['error'] : null) as String? ?? 'unknown');
        }
        await local.purgeAll();
        await client.auth.signOut();
      });
}

