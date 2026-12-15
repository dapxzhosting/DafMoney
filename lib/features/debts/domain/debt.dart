import 'package:equatable/equatable.dart';

enum DebtKind {
  owe('Utang saya', 'Saya berutang ke'),
  lend('Piutang', 'Orang yang berutang');

  const DebtKind(this.label, this.personLabel);

  final String label;
  final String personLabel;

  static DebtKind parse(String? s) =>
      s == 'lend' ? DebtKind.lend : DebtKind.owe;
}

class Installment {
  const Installment(this.tenor, this.monthly, this.extra);

  final int tenor;
  final int monthly;
  final String extra;

  String get prefix => 'Cicilan ${tenor}x $monthly/bln';

  String compose(String note) => note.isEmpty ? prefix : '$prefix · $note';

  static final _pattern = RegExp(r'^Cicilan (\d+)x (\d+)/bln(?: · (.*))?$');

  static Installment? parse(String note) {
    final m = _pattern.firstMatch(note);
    if (m == null) return null;
    final tenor = int.tryParse(m.group(1)!);
    final monthly = int.tryParse(m.group(2)!);
    if (tenor == null || monthly == null || tenor < 1 || monthly < 1) {
      return null;
    }
    return Installment(tenor, monthly, m.group(3) ?? '');
  }
}

class Debt extends Equatable {
  const Debt({
    required this.id,
    required this.person,
    required this.kind,
    required this.amount,
    required this.paid,
    required this.note,
    required this.date,
    this.dueDate,
  });

  final String id;
  final String person;
  final DebtKind kind;
  final int amount;
  final int paid;
  final String note;
  final DateTime date;
  final DateTime? dueDate;

  int get remaining => (amount - paid).clamp(0, amount).toInt();

  bool get settled => paid >= amount;

  Installment? get installment =>
      kind == DebtKind.owe ? Installment.parse(note) : null;

  int get paidInstallments {
    final i = installment;
    return i == null ? 0 : (paid ~/ i.monthly).clamp(0, i.tenor).toInt();
  }

  double get progress =>
      amount <= 0 ? 0 : (paid / amount).clamp(0.0, 1.0).toDouble();

  bool isOverdue(DateTime now) {
    final d = dueDate;
    if (d == null || settled) return false;
    final today = DateTime(now.year, now.month, now.day);
    return d.isBefore(today);
  }

  @override
  List<Object?> get props => [
    id,
    person,
    kind,
    amount,
    paid,
    note,
    date,
    dueDate,
  ];
}

int outstanding(Iterable<Debt> debts, DebtKind kind) => debts
    .where((d) => d.kind == kind)
    .fold<int>(0, (sum, d) => sum + d.remaining);

int installmentsDue(Iterable<Debt> debts) {
  var total = 0;
  for (final d in debts) {
    final i = d.installment;
    if (i == null || d.settled) continue;
    total += i.monthly < d.remaining ? i.monthly : d.remaining;
  }
  return total;
}
