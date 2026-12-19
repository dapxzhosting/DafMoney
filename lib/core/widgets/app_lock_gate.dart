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
import '../../features/auth/presentation/providers/auth_providers.dart';
import '../../features/profile/profile_photo.dart';
import '../../features/settings/presentation/providers/settings_providers.dart';
import '../error/app_exception.dart';
import '../providers/login_lock.dart';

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
  bool _loginLock = false;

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
    if (_authenticating || _loginLock) return;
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
    if (mounted) {
      setState(() {
        _locked = false;
        _loginLock = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(loginLockRequestProvider, (prev, next) {
      if (_locked) return;
      ScreenSecurityService.setSecure(true);
      setState(() {
        _locked = true;
        _loginLock = true;
        _message = 'Masukkan PIN akun untuk melanjutkan.';
      });
    });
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
              biometric: (biometric || !hasPin) && !_loginLock,
              onSignOut: _signOut,
              pinVerify: hasPin
                  ? ref.read(appPinProvider.notifier).verify
                  : null,
              pinLength: hasPin ? ref.read(appPinProvider.notifier).length : null,
              onPinOk: () => setState(() {
                _locked = false;
                _loginLock = false;
                _message = null;
              }),
            ),
          ),
      ],
    );
  }
}

class _LockScreen extends ConsumerStatefulWidget {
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
  ConsumerState<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<_LockScreen> {
  bool _forgot = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final user =
        ref.watch(authStateProvider).valueOrNull ??
        ref.read(firebaseAuthProvider).currentUser;
    final profile = ref.watch(userProfileProvider).valueOrNull;
    final name = (profile?.name.trim().isNotEmpty ?? false)
        ? profile!.name.trim()
        : ((user?.displayName?.trim().isNotEmpty ?? false)
              ? user!.displayName!.trim()
              : 'Pengguna');
    final hasPin = widget.pinVerify != null && widget.onPinOk != null;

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
                label: 'Terkunci',
                valueText: name,
                caption:
                    widget.message ??
                    user?.email ??
                    'Verifikasi untuk melihat data keuangan Anda.',
                leading: ProfileAvatar(
                  radius: 34,
                  name: name,
                  background: Colors.white.withValues(alpha: 0.22),
                  foreground: Colors.white,
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 16,
                    ),
                    child: AnimatedSize(
                      duration: const Duration(milliseconds: 340),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 380),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, animation) {
                          final forgot = child.key == const ValueKey('forgot');
                          return FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: Offset(forgot ? 0.12 : -0.12, 0),
                                end: Offset.zero,
                              ).animate(animation),
                              child: child,
                            ),
                          );
                        },
                        child: _forgot && widget.onPinOk != null
                            ? _ForgotPin(
                                key: const ValueKey('forgot'),
                                onBack: () => setState(() => _forgot = false),
                                onReset: widget.onPinOk!,
                              )
                            : Column(
                            key: const ValueKey('pad'),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (hasPin)
                                _PinLock(
                                  verify: widget.pinVerify!,
                                  onOk: widget.onPinOk!,
                                  length: widget.pinLength,
                                  onBiometric: widget.biometric
                                      ? widget.onUnlock
                                      : null,
                                )
                              else if (widget.biometric)
                                SizedBox(
                                  width: 260,
                                  child: FilledButton.icon(
                                    onPressed: () {
                                      HapticFeedback.lightImpact();
                                      widget.onUnlock();
                                    },
                                    icon: const Icon(Icons.fingerprint_rounded),
                                    label: const Text('Buka kunci'),
                                  ),
                                ),
                              if (hasPin &&
                                  widget.biometric &&
                                  widget.pinLength == null)
                                TextButton.icon(
                                  onPressed: widget.onUnlock,
                                  icon: const Icon(Icons.fingerprint_rounded),
                                  label: const Text('Gunakan sidik jari'),
                                ),
                              const SizedBox(height: 8),
                              if (hasPin)
                                TextButton(
                                  onPressed: () =>
                                      setState(() => _forgot = true),
                                  child: const Text('Lupa PIN?'),
                                ),
                              TextButton(
                                onPressed: widget.onSignOut,
                                child: const Text('Keluar dari akun'),
                              ),
                            ],
                          ),
                      ),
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

class _ForgotPin extends ConsumerStatefulWidget {
  const _ForgotPin({super.key, required this.onBack, required this.onReset});

  final VoidCallback onBack;
  final VoidCallback onReset;

  @override
  ConsumerState<_ForgotPin> createState() => _ForgotPinState();
}

class _ForgotPinState extends ConsumerState<_ForgotPin> {
  final _password = TextEditingController();
  _ResetStage _stage = _ResetStage.verify;
  bool _busy = false;
  bool _obscure = true;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  String _mask(String email) {
    final at = email.indexOf('@');
    if (at <= 1) return email;
    return '${email[0]}${'*' * (at - 1)}${email.substring(at)}';
  }

  Future<void> _confirm(Future<void> Function() verify) async {
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await verify();
      await ref.read(appPinProvider.notifier).clear();
      if (!mounted) return;
      setState(() {
        _stage = _ResetStage.done;
        _busy = false;
      });
      return;
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Gagal. Periksa koneksi internet.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _sendLink() async {
    final email = ref.read(firebaseAuthProvider).currentUser?.email;
    if (email == null) return;
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await ref.read(authRepositoryProvider).sendPasswordReset(email);
      if (mounted) {
        setState(
          () => _info =
              'Tautan dikirim ke ${_mask(email)}. Atur kata sandi baru lewat tautan itu, lalu masukkan kata sandi barunya di sini untuk mereset PIN.',
        );
      }
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Gagal mengirim email.');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final Widget view = switch (_stage) {
      _ResetStage.verify => _verifyView(context),
      _ResetStage.done => _ResetDone(
        key: const ValueKey('done'),
        onCreate: () => setState(() => _stage = _ResetStage.create),
        onSkip: widget.onReset,
      ),
      _ResetStage.create => _NewPin(
        key: const ValueKey('create'),
        onDone: widget.onReset,
        onSkip: widget.onReset,
      ),
    };
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 380),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.06),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: view,
    );
  }

  Widget _verifyView(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final auth = ref.read(authRepositoryProvider);
    final usesPassword = auth.usesPassword;

    return ConstrainedBox(
      key: const ValueKey('verify'),
      constraints: const BoxConstraints(maxWidth: 340),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Reset PIN',
            style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            usesPassword
                ? 'Masukkan kata sandi akunmu untuk membuktikan ini kamu. PIN akan dihapus dari akun, dan kamu bisa membuat PIN baru di Pengaturan.'
                : 'Akun ini masuk dengan Google. Konfirmasi dengan akun Google yang sama untuk mereset PIN. PIN akan dihapus dari akun, dan kamu bisa membuat PIN baru di Pengaturan.',
            style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          if (usesPassword) ...[
            TextField(
              controller: _password,
              obscureText: _obscure,
              enabled: !_busy,
              onSubmitted: (_) => _busy || _password.text.isEmpty
                  ? null
                  : _confirm(() => auth.reauthenticate(_password.text)),
              decoration: InputDecoration(
                labelText: 'Kata sandi akun',
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_rounded
                        : Icons.visibility_off_rounded,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () {
                      if (_password.text.isEmpty) {
                        setState(() => _error = 'Isi kata sandi dulu.');
                        return;
                      }
                      _confirm(() => auth.reauthenticate(_password.text));
                    },
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Reset PIN'),
            ),
            const SizedBox(height: 4),
            OutlinedButton.icon(
              onPressed: _busy ? null : _sendLink,
              icon: const Icon(Icons.mark_email_unread_rounded),
              label: const Text('Lupa kata sandi? Kirim tautan ke email'),
            ),
          ] else
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => _confirm(auth.reauthenticateWithGoogle),
              icon: const Icon(Icons.verified_user_rounded),
              label: const Text('Verifikasi dengan Google'),
            ),
          AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 320),
              switchInCurve: Curves.easeOutCubic,
              child: _info != null
                  ? _Notice(
                      key: ValueKey(_info),
                      icon: Icons.mark_email_read_rounded,
                      text: _info!,
                      color: cs.primary,
                    )
                  : _error != null
                  ? _Notice(
                      key: ValueKey(_error),
                      icon: Icons.error_outline_rounded,
                      text: _error!,
                      color: cs.error,
                    )
                  : const SizedBox(key: ValueKey('none'), width: double.infinity),
            ),
          ),
          TextButton(
            onPressed: _busy ? null : widget.onBack,
            child: const Text('Kembali'),
          ),
        ],
      ),
    );
  }
}

enum _ResetStage { verify, done, create }

class _ResetDone extends StatelessWidget {
  const _ResetDone({super.key, required this.onCreate, required this.onSkip});

  final VoidCallback onCreate;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 340),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: 1),
              duration: const Duration(milliseconds: 700),
              curve: Curves.elasticOut,
              builder: (context, t, child) =>
                  Transform.scale(scale: t.clamp(0.0, 1.2).toDouble(), child: child),
              child: Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.check_circle_rounded,
                  size: 44,
                  color: cs.primary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'PIN berhasil direset',
            textAlign: TextAlign.center,
            style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            'Mau buat PIN baru sekarang? PIN melindungi aplikasi saat dibuka dan saat kamu masuk di perangkat lain.',
            textAlign: TextAlign.center,
            style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: onCreate,
            icon: const Icon(Icons.pin_rounded),
            label: const Text('Buat PIN baru'),
          ),
          TextButton(onPressed: onSkip, child: const Text('Nanti saja')),
        ],
      ),
    );
  }
}

class _NewPin extends ConsumerStatefulWidget {
  const _NewPin({super.key, required this.onDone, required this.onSkip});

  final VoidCallback onDone;
  final VoidCallback onSkip;

  @override
  ConsumerState<_NewPin> createState() => _NewPinState();
}

class _NewPinState extends ConsumerState<_NewPin> {
  String? _first;
  String? _error;
  int _shake = 0;
  bool _saving = false;

  void _fail(String message) {
    setState(() {
      _error = message;
      _shake++;
    });
  }

  Future<void> _submit(String pin) async {
    if (_first == null) {
      if (!AppPinService.isValidFormat(pin)) {
        _fail('PIN harus 4-6 digit angka');
        return;
      }
      setState(() {
        _first = pin;
        _error = null;
      });
      return;
    }
    if (pin != _first) {
      _fail('Konfirmasi PIN tidak sama');
      return;
    }
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    await ref.read(appPinProvider.notifier).setPin(pin);
    messenger.showSnackBar(
      const SnackBar(content: Text('PIN baru diaktifkan.')),
    );
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final confirming = _first != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          confirming ? 'Ulangi PIN baru' : 'Buat PIN baru',
          style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          confirming
              ? 'Masukkan PIN yang sama sekali lagi.'
              : 'Pilih 4-6 digit angka, lalu tekan centang.',
          style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        PinPad(
          key: ValueKey(confirming),
          enabled: !_saving,
          error: _error,
          shake: _shake,
          onInput: () {
            if (_error != null) setState(() => _error = null);
          },
          onSubmit: _submit,
        ),
        TextButton(
          onPressed: _saving ? null : widget.onSkip,
          child: const Text('Lewati'),
        ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    super.key,
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutBack,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0).toDouble(),
        child: Transform.scale(scale: 0.92 + 0.08 * t, child: child),
      ),
      child: Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: color, height: 1.4),
              ),
            ),
          ],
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
