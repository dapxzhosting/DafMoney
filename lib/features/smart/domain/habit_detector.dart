import '../../../core/models/entry_type.dart';
import '../../../core/utils/date_utils.dart';
import '../../recurring/domain/recurring_entry.dart';
import '../../transactions/domain/money_transaction.dart';

class RoutineSuggestion {
  const RoutineSuggestion({
    required this.key,
    required this.last,
    required this.amount,
    required this.frequency,
    required this.nextDate,
    required this.count,
  });

  final String key;
  final MoneyTransaction last;
  final int amount;
  final Frequency frequency;
  final DateTime nextDate;
  final int count;
}

class MissedHabit {
  const MissedHabit(this.categoryId, this.note, this.amount);

  final String categoryId;
  final String note;
  final int amount;
}

int _median(List<int> values) => (values.toList()..sort())[values.length ~/ 2];

int _gap(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day)
    .difference(DateTime.utc(a.year, a.month, a.day))
    .inDays;

String _routineKey(EntryType type, String categoryId, String note) =>
    '${type.name}|$categoryId|${note.trim().toLowerCase()}';

List<RoutineSuggestion> detectRoutines({
  required List<MoneyTransaction> history,
  required List<RecurringEntry> existing,
  required Set<String> dismissed,
  required DateTime today,
}) {
  final now = dateOnly(today);
  final taken = {
    for (final r in existing) _routineKey(r.type, r.categoryId, r.note),
  };
  final groups = <String, List<MoneyTransaction>>{};
  for (final t in history) {
    if (t.recurringId != null) continue;
    groups
        .putIfAbsent(_routineKey(t.type, t.categoryId, t.note), () => [])
        .add(t);
  }
  final out = <RoutineSuggestion>[];
  for (final entry in groups.entries) {
    final list = entry.value..sort((a, b) => a.date.compareTo(b.date));
    if (list.length < 3 ||
        taken.contains(entry.key) ||
        dismissed.contains(entry.key)) {
      continue;
    }
    final gaps = [
      for (var i = 1; i < list.length; i++)
        _gap(list[i - 1].date, list[i].date),
    ];
    final Frequency frequency;
    if (gaps.every((g) => g >= 27 && g <= 33)) {
      frequency = Frequency.monthly;
    } else if (gaps.every((g) => g >= 6 && g <= 8)) {
      frequency = Frequency.weekly;
    } else {
      continue;
    }
    final amount = _median([for (final t in list) t.amount]);
    if (list.any((t) => (t.amount - amount).abs() > amount * 0.15)) continue;
    final last = list.last;
    final limit = frequency == Frequency.monthly ? 38 : 12;
    if (_gap(last.date, now) > limit) continue;
    var next = nextOccurrence(dateOnly(last.date), frequency, last.date.day);
    while (!next.isAfter(now)) {
      next = nextOccurrence(next, frequency, last.date.day);
    }
    out.add(
      RoutineSuggestion(
        key: entry.key,
        last: last,
        amount: amount,
        frequency: frequency,
        nextDate: next,
        count: list.length,
      ),
    );
  }
  return out;
}

MissedHabit? detectMissed({
  required List<MoneyTransaction> history,
  required DateTime day,
}) {
  final target = dateOnly(day);
  bool weekend(DateTime d) => d.weekday >= DateTime.saturday;
  final window = [
    for (var i = 1; i <= 28; i++)
      DateTime(target.year, target.month, target.day - i),
  ].where((d) => weekend(d) == weekend(target)).toList();

  final byCategory = <String, List<MoneyTransaction>>{};
  for (final t in history) {
    if (t.type != EntryType.expense || t.recurringId != null) continue;
    if (window.any((d) => isSameDay(d, t.date))) {
      byCategory.putIfAbsent(t.categoryId, () => []).add(t);
    }
  }

  MissedHabit? best;
  var bestDays = 0;
  for (final e in byCategory.entries) {
    final days = {for (final t in e.value) dateOnly(t.date)}.length;
    if (days < window.length * 0.6 || days <= bestDays) continue;
    if (history.any(
      (t) => t.categoryId == e.key && isSameDay(t.date, target),
    )) {
      continue;
    }
    bestDays = days;
    best = MissedHabit(
      e.key,
      e.value.first.note.trim(),
      _median([for (final t in e.value) t.amount]),
    );
  }
  return best;
}
