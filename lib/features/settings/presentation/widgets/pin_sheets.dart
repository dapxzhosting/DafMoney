import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'settings_sheets.dart' show showSettingsSheet;

import '../../../../core/providers/app_pin_provider.dart';
import '../../../../core/services/app_pin_service.dart';
import '../../../../core/widgets/pin_pad.dart';

class _Steps extends StatelessWidget {
  const _Steps({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      children: [
        for (var i = 0; i < count; i++)
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 280),
              height: 5,
              margin: const EdgeInsets.only(right: 6),
              color: i <= index
                  ? cs.primary
                  : cs.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
      ],
    );
  }
}

class SetPinSheet extends ConsumerStatefulWidget {
  const SetPinSheet({super.key});

  @override
  ConsumerState<SetPinSheet> createState() => _SetPinSheetState();
}

class _SetPinSheetState extends ConsumerState<SetPinSheet> {
  late final bool _hasPin = ref.read(appPinProvider);
  int _step = 0;
  String _next = '';
  String? _error;
  int _shake = 0;
  bool _saving = false;

  int get _phase => _hasPin ? _step : _step + 1;

  int get _total => _hasPin ? 3 : 2;

  void _fail(String message) {
    setState(() {
      _error = message;
      _shake++;
    });
  }

  Future<void> _submit(String pin) async {
    final notifier = ref.read(appPinProvider.notifier);
    if (_phase == 0) {
      if (!notifier.verify(pin)) {
        _fail('PIN lama salah');
        return;
      }
      setState(() {
        _step++;
        _error = null;
      });
      return;
    }
    if (_phase == 1) {
      if (!AppPinService.isValidFormat(pin)) {
        _fail('PIN harus 4-6 digit angka');
        return;
      }
      setState(() {
        _next = pin;
        _step++;
        _error = null;
      });
      return;
    }
    if (pin != _next) {
      _fail('Konfirmasi PIN tidak sama');
      return;
    }
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    await notifier.setPin(pin);
    if (nav.canPop()) nav.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(_hasPin ? 'PIN diubah.' : 'PIN aplikasi diaktifkan.'),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final titles = ['PIN lama', 'PIN baru', 'Ulangi PIN baru'];
    final hints = [
      'Masukkan PIN yang sekarang dipakai.',
      'Pilih 4-6 digit angka, lalu tekan centang.',
      'Masukkan PIN baru sekali lagi.',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Steps(count: _total, index: _step),
            const SizedBox(height: 18),
            Text(
              _hasPin ? 'Ubah PIN' : 'Atur PIN aplikasi',
              style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Text(
                '${titles[_phase]}. ${hints[_phase]}',
                key: ValueKey(_phase),
                textAlign: TextAlign.center,
                style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
            const SizedBox(height: 18),
            PinPad(
              key: ValueKey(_phase),
              enabled: !_saving,
              error: _error,
              shake: _shake,
              onInput: () {
                if (_error != null) setState(() => _error = null);
              },
              onSubmit: _submit,
            ),
            if (_step > 0)
              TextButton(
                onPressed: _saving
                    ? null
                    : () => setState(() {
                        _step = 0;
                        _next = '';
                        _error = null;
                      }),
                child: const Text('Mulai ulang'),
              ),
          ],
        ),
      ),
    );
  }
}

class PinSwitchSheet extends ConsumerStatefulWidget {
  const PinSwitchSheet({super.key, required this.enable});

  final bool enable;

  @override
  ConsumerState<PinSwitchSheet> createState() => _PinSwitchSheetState();
}

class _PinSwitchSheetState extends ConsumerState<PinSwitchSheet> {
  String? _error;
  int _shake = 0;
  bool _busy = false;

  Future<void> _submit(String pin) async {
    final notifier = ref.read(appPinProvider.notifier);
    if (!notifier.verify(pin)) {
      setState(() {
        _error = 'PIN salah';
        _shake++;
      });
      return;
    }
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    await notifier.setActive(widget.enable);
    if (nav.canPop()) nav.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(widget.enable ? 'PIN diaktifkan.' : 'PIN dimatikan.'),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.enable ? 'Aktifkan PIN' : 'Matikan PIN',
              style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              widget.enable
                  ? 'Masukkan PIN yang sudah pernah kamu buat.'
                  : 'Masukkan PIN untuk mematikannya. PIN tetap tersimpan dan bisa dinyalakan lagi.',
              textAlign: TextAlign.center,
              style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            PinPad(
              length: ref.read(appPinProvider.notifier).length,
              enabled: !_busy,
              error: _error,
              shake: _shake,
              onInput: () {
                if (_error != null) setState(() => _error = null);
              },
              onSubmit: _submit,
            ),
            if (widget.enable)
              TextButton(
                onPressed: () {
                  final nav = Navigator.of(context);
                  final root = nav.context;
                  nav.pop();
                  showSettingsSheet(root, const SetPinSheet());
                },
                child: const Text('Lupa PIN? Buat baru'),
              ),
          ],
        ),
      ),
    );
  }
}
