import 'package:daf_money/core/services/quick_entry_parser.dart';
import 'package:daf_money/core/widgets/app_lock_gate.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseQuickEntry batas nominal', () {
    test('nominal wajar tetap terbaca', () {
      expect(parseQuickEntry('makan 25rb')?.amount, 25000);
      expect(parseQuickEntry('gaji 5jt')?.amount, 5000000);
    });

    test('nominal di atas 100 miliar ditolak', () {
      expect(parseQuickEntry('gaji 99999999jt'), isNull);
      expect(parseQuickEntry('bonus 200000000000'), isNull);
    });

    test('tepat 100 miliar masih diterima', () {
      expect(parseQuickEntry('bonus 100000000000')?.amount, maxQuickAmount);
    });
  });

  group('PinThrottle.blockFor', () {
    test('tidak ada jeda sebelum 5 salah', () {
      for (final f in [0, 1, 2, 3, 4, 6, 7, 9]) {
        expect(PinThrottle.blockFor(f), Duration.zero);
      }
    });

    test('jeda berlipat dua tiap kelipatan 5 dan dibatasi 15 menit', () {
      expect(PinThrottle.blockFor(5), const Duration(seconds: 30));
      expect(PinThrottle.blockFor(10), const Duration(seconds: 60));
      expect(PinThrottle.blockFor(15), const Duration(seconds: 120));
      expect(PinThrottle.blockFor(100), const Duration(seconds: 900));
    });
  });
}
