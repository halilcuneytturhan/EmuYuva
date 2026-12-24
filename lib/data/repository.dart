import 'dart:typed_data';

import 'models.dart';

/// Uygulamanın tüm veri işlemleri. Gerçek uygulama Supabase'e,
/// örnek yuva ise ayrı ve bellekte tutulan demo verisine bağlanır;
/// ikisi asla karışmaz.
abstract class YuvaRepository {
  bool get isDemo;
  String? get currentUserId;

  // Profil ve yuvalar
  Future<Profile> myProfile();
  Future<void> updateProfile({String? displayName, String? activeHouseholdId});
  Future<List<Household>> myHouseholds();
  Future<String> createHousehold(String name, String timezone);
  Future<void> renameHousehold(String householdId, String name);

  /// Yuva rengi (Aile planı); null varsayılana döner.
  Future<void> setHouseholdColor(String householdId, String? color);
  Future<void> deleteHousehold(String householdId);

  // Üyeler ve davetler
  Future<List<Member>> members(String householdId);
  Future<String> createInvite(String householdId, MemberRole role, int maxUses, int days);
  Future<List<Invite>> invites(String householdId);
  Future<void> revokeInvite(String inviteId);
  Future<({String householdName, int memberCount, MemberRole role, bool alreadyMember})> previewInvite(String code);
  Future<String> acceptInvite(String code);
  Future<void> setRole(String householdId, String userId, MemberRole role);
  Future<void> transferOwnership(String householdId, String userId);
  Future<({int openTasks, int privateGuides, int sharedGuides})> exitPreview(String householdId, String userId);
  Future<void> removeMember(String householdId, String userId);

  // Rehberler
  Future<List<Guide>> guides(String householdId, {bool includeArchived = false, bool trash = false});
  Future<Guide> guide(String guideId);
  Future<({String id, int version})> saveGuide(Guide guide, {int? expectedVersion});
  Future<void> setGuideFlags(String guideId, {bool? pinned, bool? archived, bool? deleted});
  Future<void> verifyGuide(String guideId);
  Future<List<GuideVersion>> versions(String guideId);
  Future<List<Attachment>> attachments(String guideId);
  Future<Attachment> uploadAttachment(String householdId, String guideId, Uint8List bytes, String mime, String filename);
  Future<String> signedUrl(Attachment a);
  Future<void> deleteAttachment(Attachment a);

  // Geri bildirim ve prova
  Future<List<Feedback>> feedback(String guideId);
  Future<void> submitFeedback(String guideId, String kind, String note, {String? stepId, String? trialId});
  Future<void> resolveFeedback(String feedbackId);
  Future<void> inviteTrial(String guideId, String testerId);
  Future<List<TrialRequest>> myTrials(String householdId);
  Future<int> openFeedbackCount(String householdId);
  Future<void> saveRehearsal(String householdId, String area, List<Map<String, String>> answers);

  // İşler
  Future<List<TaskItem>> tasks(String householdId, {DateTime? from, DateTime? to});
  Future<TaskItem> task(String occurrenceId);
  Future<String> createTask(String householdId, TaskSeries series);
  Future<void> updateTask(String occurrenceId, TaskSeries series, {required bool futureToo, DateTime? dueOn});
  Future<void> completeTask(String occurrenceId);
  Future<void> setTaskStatus(String occurrenceId, TaskStatus status);

  /// [month] ayında tamamlanan işler.
  Future<List<DoneTask>> doneInMonth(String householdId, DateTime month);

  /// Ailenin ortak iş sırası (iş serisi kimlikleri, baştan sona).
  Future<void> setTaskOrder(String householdId, List<String> seriesIds);

  // Devir
  Future<({String? guideId, bool recipientCanView, bool callerCanShare})?> handoverAccessCheck(String occurrenceId, String toUser);
  Future<void> requestHandover(String occurrenceId, String toUser, String note, {bool shareGuide = false});
  Future<void> respondHandover(String handoverId, bool accept);
  Future<void> cancelHandover(String handoverId);
  Future<List<Handover>> handovers(String householdId);

  // Ana ekran
  Future<List<Activity>> activity(String householdId);

  // Abonelik ve kota
  Future<PlanInfo> planInfo(String householdId);
  Future<void> attachSubscription(String householdId);

  // Yapay zekâ (yalnız backend üzerinden)
  Future<String> transcribe(String householdId, Uint8List audio, int durationSec, String idempotencyKey);
  Future<Map<String, dynamic>> draftGuide(String householdId, String transcript, String idempotencyKey);

  // Bildirimler
  Future<Map<String, dynamic>> notificationPrefs();
  Future<void> saveNotificationPrefs(Map<String, dynamic> prefs);
  Future<void> registerDevice(String token, String platform);

  // Hesap
  Future<Map<String, dynamic>> exportData();
  Future<List<({String id, String name, int members})>> deletionBlockers();
  Future<void> deleteAccount({List<String> deleteHouseholds = const []});
}
