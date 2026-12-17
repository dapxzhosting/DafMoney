import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/snackbar.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/settings_group.dart';
import '../data/place_reminder_service.dart';
import 'routine_card.dart';
import 'smart_providers.dart';
import '../../../core/widgets/app_card.dart';

class SmartPage extends ConsumerStatefulWidget {
  const SmartPage({super.key});

  @override
  ConsumerState<SmartPage> createState() => _SmartPageState();
}

class _SmartPageState extends ConsumerState<SmartPage>
    with WidgetsBindingObserver {
  PlaceStatus? _status;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    try {
      await PlaceReminderService.refresh();
      final status = await PlaceReminderService.status();
      if (mounted) setState(() => _status = status);
    } catch (_) {}
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on PlatformException catch (e) {
      if (mounted) context.showSnack(e.message ?? 'Gagal.', error: true);
    }
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _toggle(bool value) async {
    if (value) {
      final ok = await confirmDialog(
        context,
        title: 'Aktifkan pengingat lokasi?',
        message:
            'DafMoney akan memakai lokasi di latar belakang untuk tahu kapan kamu berada di tempat yang kamu simpan.\n\n'
            '• Butuh izin lokasi "Izinkan sepanjang waktu".\n'
            '• Bisa menambah pemakaian baterai.\n'
            '• Notifikasi bisa telat atau meleset, terutama untuk tempat yang berdekatan.\n'
            '• Titik lokasi hanya disimpan di HP ini.\n\n'
            'Fitur bisa dimatikan kapan saja.',
        confirmLabel: 'Saya mengerti',
      );
      if (!ok) return;
    }
    await _run(() async {
      await PlaceReminderService.setEnabled(value);
      if (value && !(_status?.granted ?? false)) {
        await PlaceReminderService.requestPermission();
      }
    });
  }

  Future<void> _addPlace() async {
    var name = '';
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Simpan lokasi ini'),
        content: TextField(
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(hintText: 'Mis. Warkop Bang Udin'),
          onChanged: (v) => name = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, name.trim()),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (result == null || result.isEmpty) return;
    await _run(() => PlaceReminderService.addHere(result));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final missed = ref.watch(missedProvider);
    final status = _status;
    final enabled = status?.enabled ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text('Fitur pintar')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        children: [
          SettingsGroup(
            title: 'Spesial',
            children: [
              SwitchListTile(
                secondary: const SettingsIcon(Icons.location_on_rounded),
                title: const Text(
                  'Pengingat di tempat jajan',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Diingatkan mencatat saat kamu di warkop atau warung.',
                ),
                value: enabled,
                onChanged: status == null || _busy ? null : _toggle,
              ),
            ],
          ),
          if (enabled) ...[
            if (!status!.granted)
              AppCard(
                color: cs.errorContainer,
                child: ListTile(
                  leading: const Icon(Icons.warning_amber_rounded),
                  title: const Text(
                    'Izin belum lengkap, pengingat belum aktif',
                  ),
                  subtitle: Text(switch (status.permission) {
                    'background' =>
                      'Pilih "Izinkan sepanjang waktu" untuk lokasi.',
                    'notification' => 'Izinkan notifikasi.',
                    _ => 'Izinkan lokasi akurat.',
                  }),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _run(PlaceReminderService.requestPermission),
                ),
              ),
            for (final p in status.places)
              ListTile(
                leading: const Icon(Icons.storefront_rounded),
                title: Text(p.name),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: _busy
                      ? null
                      : () => _run(() => PlaceReminderService.remove(p.id)),
                ),
              ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _busy || !status.granted ? null : _addPlace,
              icon: const Icon(Icons.add_location_alt_rounded),
              label: const Text('Simpan lokasi saya sekarang'),
            ),
          ],
          const SizedBox(height: 16),
          SettingsGroup(
            title: 'Kebiasaan',
            children: [
              SwitchListTile(
                secondary: const SettingsIcon(
                  Icons.notification_important_rounded,
                ),
                title: const Text(
                  'Pengingat "ada yang lupa"',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Mempelajari kebiasaan 4 minggu terakhir. Perlu buka aplikasi sesekali.',
                ),
                value: missed.enabled,
                onChanged: (v) =>
                    ref.read(missedProvider.notifier).set(enabled: v),
              ),
              if (missed.enabled)
                ListTile(
                  leading: const SettingsIcon(Icons.schedule_rounded),
                  title: const Text(
                    'Jam pengingat',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  trailing: Text(
                    '${missed.hour.toString().padLeft(2, '0')}.00',
                  ),
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(hour: missed.hour, minute: 0),
                      helpText: 'Menit diabaikan',
                    );
                    if (picked != null) {
                      await ref
                          .read(missedProvider.notifier)
                          .set(hour: picked.hour);
                    }
                  },
                ),
            ],
          ),
          const RoutineSuggestionCard(),
        ],
      ),
    );
  }
}
