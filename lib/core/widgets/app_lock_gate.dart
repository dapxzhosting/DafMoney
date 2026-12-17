import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/app_constants.dart';
import '../providers/app_lock_providers.dart';
import '../providers/app_pin_provider.dart';
import '../providers/firebase_providers.dart';
import '../providers/session_providers.dart';
import '../providers/shared_prefs_provider.dart';
import '../services/app_pin_service.dart';
import '../services/biometric_service.dart';
import '../services/screen_security_service.dart';
import '../services/widget_service.dart';
import 'hero_header.dart';
import 'pin_pad.dart';

class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver {
  late bool _locked;
  bool _authenticating = false;
  DateTime? _leftAt;
  String? _message;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _locked = _initialLocked();
    ScreenSecurityService.load(ref.read(sharedPrefsProvider));
    ScreenSecurityService.setSecure(_locked);
    if (_locked) WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  bool _initialLocked() {
    final uid = ref.read(uidProvider) ??
        ref.read(firebaseAuthProvider).currentUser?.uid;
    if (uid == null) return false;
    final prefs = ref.read(sharedPrefsProvider);
    return (prefs.getBool('${AppConstants.appLockKey}_$uid') ?? false) ||
        AppPinService.active(prefs, uid);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (!_authenticating) _leftAt ??= DateTime.now();
      return;
    }
    if (state != AppLifecycleState.resumed) return;
    final left = _leftAt;
    _leftAt = null;
    if (left == null || _authenticating || _locked) return;
    if (!ref.read(appLockEnabledProvider) && !ref.read(appPinProvider)) return;
    final grace = ref.read(appLockGraceProvider);
    if (DateTime.now().difference(left).inSeconds >= grace) {
      setState(() {
        _locked = true;
        _message = null;
      });
      _unlock();
    }
  }

  Future<void> _unlock() async {
    if (_authenticating) return;
    final hasPin = ref.read(appPinProvider);
    if (hasPin && !ref.read(appLockEnabledProvider)) {
      setState(() => _message = 'Masukkan PIN DafMoney untuk membuka.');
      return;
    }
    _authenticating = true;
    final result = await BiometricService.authenticate(biometricOnly: hasPin);
    _authenticating = false;
    _leftAt = null;
    if (!mounted) return;
    setState(() {
      switch (result) {
        case AuthResult.success:
          _locked = false;
          _message = null;
        case AuthResult.failed:
          _message = hasPin
              ? 'Masukkan PIN atau ketuk "Buka kunci" untuk sidik jari.'
              : 'Verifikasi dibatalkan. Ketuk "Buka kunci" untuk mencoba lagi.';
        case AuthResult.unavailable:
          _message = hasPin
              ? 'Masukkan PIN DafMoney untuk membuka.'
              : 'Kunci layar perangkat tidak aktif. Aktifkan sidik jari atau PIN di pengaturan perangkat, atau keluar dari akun.';
      }
    });
  }

  Future<void> _signOut() async {
    await ref
        .read(appLockEnabledProvider.notifier)
        .set(false, syncRemote: false);
    await ref.read(appPinProvider.notifier).clear();
    await ref.read(firebaseAuthProvider).signOut();
    await WidgetService.clear();
    if (mounted) setState(() => _locked = false);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(appPinProvider, (prev, next) {
      ScreenSecurityService.setSecure(next || ref.read(appLockEnabledProvider));
    });
    ref.listen<bool>(appLockEnabledProvider, (prev, next) {
      final hasPin = ref.read(appPinProvider);
      ScreenSecurityService.setSecure(next || hasPin);
      if (!next && !hasPin && _locked) setState(() => _locked = false);
      if (!(prev ?? false) &&
          next &&
          !_locked &&
          ref.read(appLockEnabledProvider.notifier).changedByRemote) {
        setState(() {
          _locked = true;
          _message = null;
        });
        _unlock();
      }
    });

    final hasPin = ref.watch(appPinProvider);
    final biometric = ref.watch(appLockEnabledProvider);
    return Stack(
      children: [
        widget.child,
        if (_locked)
          Positioned.fill(
            child: _LockScreen(
              message: _message,
              onUnlock: _unlock,
              biometric: biometric || !hasPin,
              onSignOut: _signOut,
              pinVerify: hasPin
                  ? ref.read(appPinProvider.notifier).verify
                  : null,
              pinLength: hasPin ? ref.read(appPinProvider.notifier).length : null,
              onPinOk: () => setState(() {
                _locked = false;
                _message = null;
              }),
            ),
          ),
      ],
    );
  }
}

class _LockScreen extends StatelessWidget {
  const _LockScreen({
    required this.message,
    required this.onUnlock,
    required this.onSignOut,
    required this.biometric,
    this.pinVerify,
    this.pinLength,
    this.onPinOk,
  });

  final String? message;
  final VoidCallback onUnlock;
  final VoidCallback onSignOut;
  final bool biometric;
  final bool Function(String pin)? pinVerify;
  final int? pinLength;
  final VoidCallback? onPinOk;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasPin = pinVerify != null && onPinOk != null;
    return PopScope(
      canPop: false,
      child: Material(
        color: cs.surface,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              HeroHeader(
                topInset: MediaQuery.paddingOf(context).top,
                label: 'DafMoney',
                valueText: 'Terkunci',
                caption: message ?? 'Verifikasi untuk melihat data keuangan Anda.',
                leading: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.lock_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 16,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (hasPin)
                          _PinLock(
                            verify: pinVerify!,
                            onOk: onPinOk!,
                            length: pinLength,
                            onBiometric: biometric ? onUnlock : null,
                          )
                        else if (biometric)
                          SizedBox(
                            width: 260,
                            child: FilledButton.icon(
                              onPressed: () {
                                HapticFeedback.lightImpact();
                                onUnlock();
                              },
                              icon: const Icon(Icons.fingerprint_rounded),
                              label: const Text('Buka kunci'),
                            ),
                          ),
                        if (hasPin && biometric && pinLength == null)
                          TextButton.icon(
                            onPressed: onUnlock,
                            icon: const Icon(Icons.fingerprint_rounded),
                            label: const Text('Gunakan sidik jari'),
                          ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: onSignOut,
                          child: const Text('Keluar dari akun'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PinThrottle {
  PinThrottle._();

  static const _failsKey = 'app_pin_fail_count';
  static const _untilKey = 'app_pin_blocked_until_ms';

  static Duration blockFor(int fails) {
    if (fails <= 0 || fails % 5 != 0) return Duration.zero;
    final step = (fails ~/ 5) - 1;
    final seconds = 30 * (1 << (step > 5 ? 5 : step));
    return Duration(seconds: seconds > 900 ? 900 : seconds);
  }

  static Future<({int fails, DateTime? until})> load() async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    final ms = p.getInt(_untilKey);
    return (
      fails: p.getInt(_failsKey) ?? 0,
      until: ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms),
    );
  }

  static Future<DateTime?> recordFailure(int fails) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_failsKey, fails);
    final d = blockFor(fails);
    if (d == Duration.zero) return null;
    final until = DateTime.now().add(d);
    await p.setInt(_untilKey, until.millisecondsSinceEpoch);
    return until;
  }

  static Future<void> reset() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_failsKey);
    await p.remove(_untilKey);
  }
}

class _PinLock extends StatefulWidget {
  const _PinLock({
    required this.verify,
    required this.onOk,
    this.length,
    this.onBiometric,
  });

  final bool Function(String pin) verify;
  final VoidCallback onOk;
  final int? length;
  final VoidCallback? onBiometric;

  @override
  State<_PinLock> createState() => _PinLockState();
}

class _PinLockState extends State<_PinLock> {
  int _fails = 0;
  DateTime? _blockedUntil;
  String? _error;
  bool _loaded = false;
  int _shake = 0;

  @override
  void initState() {
    super.initState();
    PinThrottle.load().then((v) {
      if (!mounted) return;
      setState(() {
        _fails = v.fails;
        _blockedUntil = v.until;
        _loaded = true;
      });
    });
  }

  bool get _blocked {
    final u = _blockedUntil;
    return u != null && DateTime.now().isBefore(u);
  }

  String _waitText(int seconds) =>
      seconds >= 60 ? '${(seconds / 60).ceil()} menit' : '$seconds detik';

  void _submit(String pin) {
    if (!_loaded) return;
    if (_blocked) {
      final s = _blockedUntil!.difference(DateTime.now()).inSeconds + 1;
      setState(() {
        _shake++;
        _error = 'Terlalu banyak percobaan. Coba lagi dalam ${_waitText(s)}.';
      });
      return;
    }
    if (widget.verify(pin)) {
      HapticFeedback.lightImpact();
      _fails = 0;
      _blockedUntil = null;
      PinThrottle.reset();
      widget.onOk();
      return;
    }
    HapticFeedback.heavyImpact();
    _fails++;
    final wait = PinThrottle.blockFor(_fails);
    _blockedUntil = wait == Duration.zero ? null : DateTime.now().add(wait);
    PinThrottle.recordFailure(_fails);
    setState(() {
      _shake++;
      _error = wait == Duration.zero
          ? 'PIN salah.'
          : 'Terlalu banyak percobaan. Coba lagi dalam ${_waitText(wait.inSeconds)}.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return PinPad(
      length: widget.length,
      error: _error,
      shake: _shake,
      onInput: () {
        if (_error != null) setState(() => _error = null);
      },
      onSubmit: _submit,
      leftIcon: Icons.fingerprint_rounded,
      onLeft: widget.onBiometric,
    );
  }
}
