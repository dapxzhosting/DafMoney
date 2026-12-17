import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/app_lock_providers.dart';
import '../../../../core/providers/app_pin_provider.dart';
import '../../../../core/services/biometric_service.dart';
import '../../../../core/utils/snackbar.dart';
import 'pin_sheets.dart';
import 'settings_sheets.dart' show showSettingsSheet;
import '../../../../core/providers/shared_prefs_provider.dart';
import '../../../../core/services/screen_security_service.dart';

class AppLockSection extends ConsumerWidget {
  const AppLockSection({super.key});

  Future<void> _toggle(BuildContext context, WidgetRef ref, bool on) async {
    final notifier = ref.read(appLockEnabledProvider.notifier);
    if (on) {
      if (!await BiometricService.isSupported()) {
        if (context.mounted) {
          context.showSnack(
            'Aktifkan sidik jari atau PIN/pola di pengaturan perangkat dulu.',
            error: true,
          );
        }
        return;
      }
      final r = await BiometricService.authenticate(
        reason: 'Verifikasi untuk mengaktifkan kunci aplikasi',
      );
      if (r == AuthResult.success) {
        await notifier.set(true);
      } else if (context.mounted) {
        context.showSnack(
          'Verifikasi gagal. Kunci aplikasi tidak diaktifkan.',
          error: true,
        );
      }
      return;
    }
    final r = await BiometricService.authenticate(
      reason: 'Verifikasi untuk mematikan kunci aplikasi',
    );
    if (r == AuthResult.success || r == AuthResult.unavailable) {
      await notifier.set(false);
    } else if (context.mounted) {
      context.showSnack('Verifikasi gagal. Kunci tetap aktif.', error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tt = Theme.of(context).textTheme;
    final enabled = ref.watch(appLockEnabledProvider);
    final grace = ref.watch(appLockGraceProvider);
    final hasPin = ref.watch(appPinProvider);
    String label(int s) =>
        s == 0 ? 'Langsung' : (s == 60 ? '1 menit' : '5 menit');

    return Column(
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.fingerprint_rounded),
          title: const Text(
            'Buka dengan sidik jari',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: const Text(
            'Sidik jari atau wajah. Tanpa PIN aplikasi, kunci layar HP jadi cadangan.',
          ),
          value: enabled,
          onChanged: (v) => _toggle(context, ref, v),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.pin_outlined),
          title: const Text(
            'Buka dengan PIN aplikasi',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: const Text('PIN 4-6 digit buatan DafMoney sendiri'),
          value: hasPin,
          onChanged: (v) => showSettingsSheet(
            context,
            !v
                ? const PinSwitchSheet(enable: false)
                : ref.read(appPinProvider.notifier).stored
                ? const PinSwitchSheet(enable: true)
                : const SetPinSheet(),
          ),
        ),
        if (hasPin)
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Ubah PIN'),
            onTap: () => showSettingsSheet(context, const SetPinSheet()),
          ),
        if (enabled || hasPin)
          StatefulBuilder(
            builder: (context, setState) => SwitchListTile(
              secondary: const Icon(Icons.screenshot_rounded),
              title: const Text(
                'Izinkan screenshot',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Isi aplikasi juga terlihat di rekaman layar dan aplikasi terbaru.',
              ),
              value: ScreenSecurityService.allowed,
              onChanged: (v) async {
                await ScreenSecurityService.setAllowed(
                  ref.read(sharedPrefsProvider),
                  v,
                );
                if (context.mounted) setState(() {});
              },
            ),
          ),
        AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          child: enabled || hasPin
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Kunci kembali setelah ditinggalkan',
                        style: tt.labelLarge,
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<int>(
                          showSelectedIcon: false,
                          segments: [
                            for (final s in AppLockGrace.options)
                              ButtonSegment(value: s, label: Text(label(s))),
                          ],
                          selected: {grace},
                          onSelectionChanged: (v) => ref
                              .read(appLockGraceProvider.notifier)
                              .set(v.first),
                        ),
                      ),
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}
