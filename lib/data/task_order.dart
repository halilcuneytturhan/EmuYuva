import 'models.dart';

/// Listenin sırası. [mine] verilirse kişinin kendi sırası, verilmezse ailenin
/// ortak sırası geçerlidir. Sıralanmamış işler sona, tarih sırasıyla gelir.
/// Sıra iş serisine bağlıdır; tekrarlanan iş ertesi gün de yerini korur.
List<TaskItem> sortTasks(Iterable<TaskItem> items, {List<String>? mine}) {
  const last = 1 << 30;
  final rank = mine == null ? null : {for (var i = 0; i < mine.length; i++) mine[i]: i};
  int of(TaskItem t) => (rank == null ? t.series.sortOrder : rank[t.series.id]) ?? last;
  final list = items.indexed.toList()
    ..sort((a, b) {
      var c = of(a.$2).compareTo(of(b.$2));
      if (c == 0) c = a.$2.dueOn.compareTo(b.$2.dueOn);
      return c == 0 ? a.$1.compareTo(b.$1) : c;
    });
  return [for (final (_, t) in list) t];
}

/// Ekrandaki bölümün yeni sırasını bütün sıraya işler: bölümdeki işler kendi
/// yerlerini aralarında değiştirir, bölümde olmayanların yeri bozulmaz.
List<String> mergeOrder(List<String> all, List<String> moved) {
  final next = moved.toSet().toList();
  final set = next.toSet();
  final base = {...all, ...next}.toList();
  var i = 0;
  return [for (final id in base) set.contains(id) ? next[i++] : id];
}
