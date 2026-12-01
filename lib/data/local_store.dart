import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'local_store.g.dart';

/// Önbellek: son görüntülenen ve çevrimdışı seçilen rehberler, iş listeleri.
/// Her kayıt kullanıcı ve yuvaya bağlıdır; çıkışta / erişim kaldırılınca silinir.
class CacheEntries extends Table {
  TextColumn get key => text()();
  TextColumn get userId => text()();
  TextColumn get householdId => text()();
  TextColumn get payload => text()();
  BoolColumn get keepOffline => boolean().withDefault(const Constant(false))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {key, userId};
}

/// Çevrimdışı yazma kuyruğu. [id] aynı zamanda idempotency anahtarıdır.
class PendingOps extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get householdId => text()();
  TextColumn get kind => text()(); // complete_task | save_guide | set_status
  TextColumn get payload => text()();
  TextColumn get status => text().withDefault(const Constant('pending'))(); // pending | failed | conflict
  TextColumn get error => text().nullable()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [CacheEntries, PendingOps])
class LocalStore extends _$LocalStore {
  LocalStore([QueryExecutor? e]) : super(e ?? driftDatabase(name: 'emuyuva'));

  @override
  int get schemaVersion => 1;

  Future<void> put(String userId, String householdId, String key, Object json, {bool? keepOffline}) async {
    final existing = await (select(cacheEntries)..where((t) => t.key.equals(key) & t.userId.equals(userId))).getSingleOrNull();
    await into(cacheEntries).insertOnConflictUpdate(CacheEntriesCompanion.insert(
      key: key,
      userId: userId,
      householdId: householdId,
      payload: jsonEncode(json),
      keepOffline: Value(keepOffline ?? existing?.keepOffline ?? false),
      updatedAt: DateTime.now(),
    ));
  }

  Future<T?> get<T>(String userId, String key) async {
    final row = await (select(cacheEntries)..where((t) => t.key.equals(key) & t.userId.equals(userId))).getSingleOrNull();
    return row == null ? null : jsonDecode(row.payload) as T;
  }

  Future<bool> isOffline(String userId, String key) async {
    final row = await (select(cacheEntries)..where((t) => t.key.equals(key) & t.userId.equals(userId))).getSingleOrNull();
    return row?.keepOffline ?? false;
  }

  Future<void> remove(String userId, String key) =>
      (delete(cacheEntries)..where((t) => t.key.equals(key) & t.userId.equals(userId))).go();

  /// Son görüntülenen 30 rehber + çevrimdışı işaretlenenler tutulur.
  Future<void> trimRecent(String userId) async {
    final rows = await (select(cacheEntries)
          ..where((t) => t.userId.equals(userId) & t.key.like('guide:%') & t.keepOffline.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
        .get();
    for (final r in rows.skip(30)) {
      await remove(userId, r.key);
    }
  }

  Future<void> enqueue(String id, String userId, String householdId, String kind, Map<String, dynamic> payload) =>
      into(pendingOps).insertOnConflictUpdate(PendingOpsCompanion.insert(
          id: id, userId: userId, householdId: householdId, kind: kind, payload: jsonEncode(payload), createdAt: DateTime.now()));

  Future<List<PendingOp>> pending(String userId) =>
      (select(pendingOps)..where((t) => t.userId.equals(userId))..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).get();

  Stream<List<PendingOp>> watchPending(String userId) =>
      (select(pendingOps)..where((t) => t.userId.equals(userId))..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).watch();

  Future<void> markOp(String id, String status, {String? error}) => (update(pendingOps)..where((t) => t.id.equals(id))).write(
      PendingOpsCompanion(status: Value(status), error: Value(error), attempts: const Value.absent()));

  Future<void> bumpAttempt(String id) => customStatement('UPDATE pending_ops SET attempts = attempts + 1 WHERE id = ?', [id]);

  Future<void> removeOp(String id) => (delete(pendingOps)..where((t) => t.id.equals(id))).go();

  /// Bir yuvaya erişim kaldırıldığında o yuvanın yerel verisi silinir.
  Future<void> purgeHousehold(String userId, String householdId) async {
    await (delete(cacheEntries)..where((t) => t.userId.equals(userId) & t.householdId.equals(householdId))).go();
    await (delete(pendingOps)..where((t) => t.userId.equals(userId) & t.householdId.equals(householdId))).go();
  }

  /// Çıkış / hesap değişimi: bütün yerel veri silinir (bekleyen işlemler dahil;
  /// çıkış ekranı bekleyen işlem varsa önce uyarır).
  Future<void> purgeAll() async {
    await delete(cacheEntries).go();
    await delete(pendingOps).go();
  }

  Future<Set<String>> cachedHouseholds(String userId) async {
    final q = selectOnly(cacheEntries, distinct: true)
      ..addColumns([cacheEntries.householdId])
      ..where(cacheEntries.userId.equals(userId));
    return (await q.get()).map((r) => r.read(cacheEntries.householdId)!).toSet();
  }
}
