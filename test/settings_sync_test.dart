import 'package:daf_money/core/providers/settings_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('nilai pengaturan diterapkan sesuai tipenya', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await applyPrefValue(prefs, 'a', encodePrefValue(true));
    await applyPrefValue(prefs, 'b', encodePrefValue(19));
    await applyPrefValue(prefs, 'c', encodePrefValue('halo'));
    await applyPrefValue(prefs, 'd', encodePrefValue(['x', 'y']));
    expect(prefs.getBool('a'), true);
    expect(prefs.getInt('b'), 19);
    expect(prefs.getString('c'), 'halo');
    expect(prefs.getStringList('d'), ['x', 'y']);
  });

  test('kunci per akun memakai akhiran uid', () {
    final pin = syncedKeys.firstWhere((k) => k.name == 'app_pin_hash');
    expect(pin.localKey('u1'), 'app_pin_hash_u1');
    final hide = syncedKeys.firstWhere((k) => k.name == 'hide_balance');
    expect(hide.localKey('u1'), 'hide_balance');
  });
}
