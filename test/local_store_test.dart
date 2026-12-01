import 'package:drift/native.dart';
import 'package:emuyuva/core/errors.dart';
import 'package:emuyuva/data/local_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late LocalStore db;
  setUp(() => db = LocalStore(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('kuyruk: aynı idempotency anahtarı tek kayıt', () async {
    await db.enqueue('complete:1', 'u', 'h', 'complete_task', {'occurrence': '1'});
    await db.enqueue('complete:1', 'u', 'h', 'complete_task', {'occurrence': '1'});
    expect((await db.pending('u')).length, 1);
  });

  test('erişim kaldırılan yuvanın yerel verisi temizlenir, diğerleri kalır', () async {
    await db.put('u', 'h1', 'guide:a', {'x': 1});
    await db.put('u', 'h2', 'guide:b', {'x': 2});
    await db.enqueue('complete:9', 'u', 'h1', 'complete_task', {});
    await db.purgeHousehold('u', 'h1');
    expect(await db.get<Map<String, dynamic>>('u', 'guide:a'), isNull);
    expect(await db.get<Map<String, dynamic>>('u', 'guide:b'), isNotNull);
    expect(await db.pending('u'), isEmpty);
  });

  test('kullanıcılar arası önbellek karışmaz; çıkışta hepsi silinir', () async {
    await db.put('u1', 'h', 'tasks:h', [1]);
    expect(await db.get<List<dynamic>>('u2', 'tasks:h'), isNull);
    await db.purgeAll();
    expect(await db.get<List<dynamic>>('u1', 'tasks:h'), isNull);
  });

  test('çevrimdışı işaretli rehber son görüntülenenler kırpılırken korunur', () async {
    await db.put('u', 'h', 'guide:keep', {}, keepOffline: true);
    for (var i = 0; i < 35; i++) {
      await db.put('u', 'h', 'guide:$i', {});
    }
    await db.trimRecent('u');
    expect(await db.isOffline('u', 'guide:keep'), isTrue);
    expect(await db.get<Map<String, dynamic>>('u', 'guide:keep'), isNotNull);
    expect(await db.get<Map<String, dynamic>>('u', 'guide:0'), isNull);
  });

  test('ağ hataları çevrimdışı olarak sınıflanır, teknik kod gösterilmez', () {
    expect(AppError.from(Exception('ClientException: Failed host lookup')).isOffline, isTrue);
    expect(AppError.from(Exception('PostgrestException(message: version_conflict)')).isConflict, isTrue);
    expect(AppError.from(Exception('weird 23505')).message, isNot(contains('23505')));
  });
}
