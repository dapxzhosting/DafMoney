import 'money_transaction.dart';

final _tagPattern = RegExp(r'(?:^|\s)#([\p{L}\p{N}_]{1,24})', unicode: true);

List<String> extractTags(String note) => [
  for (final m in _tagPattern.allMatches(note)) m.group(1)!.toLowerCase(),
];

bool hasTag(MoneyTransaction t, String tag) =>
    extractTags(t.note).contains(tag);

List<String> topTags(Iterable<MoneyTransaction> history, {int limit = 12}) {
  final counts = <String, int>{};
  for (final t in history) {
    for (final tag in extractTags(t.note).toSet()) {
      counts[tag] = (counts[tag] ?? 0) + 1;
    }
  }
  final keys = counts.keys.toList()
    ..sort((a, b) {
      final c = counts[b]!.compareTo(counts[a]!);
      return c != 0 ? c : a.compareTo(b);
    });
  return keys.take(limit).toList();
}
