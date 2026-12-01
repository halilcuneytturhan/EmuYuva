import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../app/config.dart';
import '../data/models.dart';
import '../data/repository.dart';

/// İki kanal:
/// • Yerel hatırlatmalar: kullanıcının kendisine atanmış işler için, cihazda planlanır.
/// • Uzak bildirimler (FCM/APNs): kullanıcılar arası olaylar (devir, atama, prova, geri bildirim);
///   sunucudaki notification_outbox → push-dispatch Edge Function ile gönderilir.
/// Firebase yalnızca push teslimi için kullanılır (Supabase'in yerleşik push servisi yok).
class NotificationService {
  NotificationService._();
  static final instance = NotificationService._();

  final _local = FlutterLocalNotificationsPlugin();
  final _tapController = StreamController<String>.broadcast();
  bool _firebaseReady = false;
  StreamSubscription<String>? _tokenSub;

  /// Bildirime dokununca açılacak rota.
  Stream<String> get taps => _tapController.stream;

  Future<void> init() async {
    tzdata.initializeTimeZones();
    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
      ),
      onDidReceiveNotificationResponse: (r) {
        if (r.payload != null) _tapController.add(r.payload!);
      },
    );
    final launch = await _local.getNotificationAppLaunchDetails();
    final payload = launch?.notificationResponse?.payload;
    if (launch?.didNotificationLaunchApp == true && payload != null) {
      scheduleMicrotask(() => _tapController.add(payload));
    }
    await _initFirebase();
  }

  Future<void> _initFirebase() async {
    if (!AppConfig.hasFirebase) return;
    try {
      await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: AppConfig.firebaseApiKey,
          appId: Platform.isIOS ? AppConfig.firebaseIosAppId : AppConfig.firebaseAndroidAppId,
          messagingSenderId: AppConfig.firebaseSenderId,
          projectId: AppConfig.firebaseProjectId,
        ),
      );
      _firebaseReady = true;
      FirebaseMessaging.onMessageOpenedApp.listen((m) => _openRoute(m.data));
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) scheduleMicrotask(() => _openRoute(initial.data));
      FirebaseMessaging.onMessage.listen((m) {
        // Uygulama açıkken: genel başlıkla yerel bildirim; içerik metni yok.
        final n = m.notification;
        if (n == null) return;
        _local.show(
          id: m.hashCode,
          title: n.title,
          body: 'Ayrıntılar için dokun',
          notificationDetails: _details('events', 'Aile etkinlikleri'),
          payload: m.data['route'] as String?,
        );
      });
    } catch (e) {
      debugPrint('Firebase başlatılamadı');
    }
  }

  void _openRoute(Map<String, dynamic> data) {
    final route = data['route'];
    if (route is String && route.startsWith('/')) _tapController.add(route);
  }

  NotificationDetails _details(String channel, String name) => NotificationDetails(
        android: AndroidNotificationDetails(channel, name, importance: Importance.high, visibility: NotificationVisibility.private),
        iOS: const DarwinNotificationDetails(),
      );

  /// İzni bağlam içinde, kullanıcı bir özelliği açtığında iste.
  Future<bool> requestPermission() async {
    if (Platform.isIOS) {
      final ok = await _local.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(alert: true, badge: true, sound: true);
      if (_firebaseReady) await FirebaseMessaging.instance.requestPermission();
      return ok ?? false;
    }
    final ok = await _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
    return ok ?? false;
  }

  /// Push anahtarını sunucuya kaydeder (Firebase yapılandırılmışsa).
  Future<void> registerDevice(YuvaRepository repo) async {
    if (!_firebaseReady || repo.isDemo) return;
    try {
      final platform = Platform.isIOS ? 'ios' : 'android';
      _tokenSub?.cancel();
      _tokenSub = FirebaseMessaging.instance.onRegistered.listen((t) => repo.registerDevice(t, platform).ignore());
      await FirebaseMessaging.instance.register();
    } catch (_) {}
  }

  /// Bana atanmış, hatırlatması olan açık işler için yerel bildirimleri yeniden planlar.
  /// Yuva saat dilimine göre hesaplanır; saat dilimi değişirse yeniden çağrılır.
  Future<void> rescheduleReminders({required List<TaskItem> tasks, required String? me, required String timezone, required bool enabled, String? quietStart, String? quietEnd}) async {
    await _local.cancelAll();
    if (!enabled || me == null) return;
    tz.Location loc;
    try {
      loc = tz.getLocation(timezone);
    } catch (_) {
      loc = tz.getLocation('Europe/Istanbul');
    }
    final now = tz.TZDateTime.now(loc);
    var count = 0;
    for (final t in tasks) {
      if (t.isClosed || t.assigneeId != me || t.series.remindMinutesBefore == null) continue;
      final parts = (t.series.dueTime ?? '09:00').split(':');
      var at = tz.TZDateTime(loc, t.dueOn.year, t.dueOn.month, t.dueOn.day, int.parse(parts[0]), int.parse(parts[1])).subtract(Duration(minutes: t.series.remindMinutesBefore!));
      at = _shiftOutOfQuiet(at, quietStart, quietEnd);
      if (at.isBefore(now)) continue;
      await _local.zonedSchedule(
        id: t.id.hashCode & 0x7fffffff,
        title: 'Hatırlatma',
        body: 'Bugün sana ait bir iş var', // kilit ekranında iş adı gösterilmez
        scheduledDate: at,
        notificationDetails: _details('reminders', 'İş hatırlatmaları'),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: '/tasks/${t.id}',
      );
      if (++count >= 50) break; // platform sınırları
    }
  }

  tz.TZDateTime _shiftOutOfQuiet(tz.TZDateTime at, String? start, String? end) {
    if (start == null || end == null) return at;
    int m(String s) => int.parse(s.substring(0, 2)) * 60 + int.parse(s.substring(3, 5));
    final s = m(start), e = m(end), cur = at.hour * 60 + at.minute;
    final inQuiet = s <= e ? cur >= s && cur < e : cur >= s || cur < e;
    if (!inQuiet) return at;
    var shifted = tz.TZDateTime(at.location, at.year, at.month, at.day, e ~/ 60, e % 60);
    if (shifted.isBefore(at)) shifted = shifted.add(const Duration(days: 1));
    return shifted;
  }

  Future<void> clearAll() => _local.cancelAll();
}
