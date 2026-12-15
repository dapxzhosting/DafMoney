import 'package:daf_money/features/allocation/allocation.dart';
import 'package:daf_money/features/transactions/domain/tags.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mengambil tag dari catatan', () {
    expect(extractTags('makan siang #Kantor #tim_a'), ['kantor', 'tim_a']);
    expect(extractTags('email a#b tidak dihitung'), isEmpty);
  });

  test('rencana alokasi melewati dompet asal', () {
    const state = AllocationState(
      active: true,
      rules: [AllocationRule('a', 20), AllocationRule('b', 10)],
    );
    final plan = state.plan(5000000, 'a');
    expect(plan.length, 1);
    expect(plan.first.walletId, 'b');
    expect(plan.first.amount, 500000);
  });
}
