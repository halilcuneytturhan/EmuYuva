import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../app/theme.dart';
import '../data/models.dart';

/// iPhone ana ekran widget'ına giden veri. Yalnız bu telefonda durur; okuyan
/// kod `ios/YuvaWidget/YuvaWidget.swift`. Aile planı yoksa iş adları hiç yazılmaz.
Map<String, dynamic> widgetPayload({required Household household, required List<TaskItem> tasks, required String? me, required DateTime today}) {
  if (!household.isFamily) return const {'state': 'locked', 'tasks': <Object>[]};
  String hex(Color c) => (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
  final band = HouseColor.parse(household.color).band;
  // Uygulama açılmasa da widget gün gün ilerlesin diye önümüzdeki hafta da yazılır.
  final end = dateOnly(today).add(const Duration(days: 7));
  return {
    'state': 'ok',
    'top': hex(band.top),
    'bottom': hex(band.bottom),
    'tasks': [
      for (final t in tasks.where((t) => !t.isClosed && (t.assigneeId == null || t.assigneeId == me) && t.dueOn.isBefore(end)).take(40))
        {'title': t.series.title, 'due': isoDate(t.dueOn), 'anyone': t.assigneeId == null},
    ],
  };
}

class HomeWidgetService {
  HomeWidgetService._();
  static const _channel = MethodChannel('emuyuva/widget');
  static String? _last;

  static Future<void> update(Map<String, dynamic> payload) async {
    if (!Platform.isIOS) return;
    final json = jsonEncode(payload);
    if (json == _last) return;
    try {
      await _channel.invokeMethod<void>('update', json);
      _last = json;
    } catch (_) {} // widget güncellenemese de uygulama çalışmaya devam eder
  }

  /// Çıkışta iş adları telefonun ana ekranında kalmasın.
  static Future<void> clear() => update(const {'state': 'signedOut', 'tasks': <Object>[]});
}
