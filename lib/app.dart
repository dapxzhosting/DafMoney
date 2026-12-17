import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants/app_constants.dart';
import 'core/providers/firebase_providers.dart';
import 'core/providers/reminder_provider.dart';
import 'core/providers/session_providers.dart';
import 'core/router/app_router.dart';
import 'core/services/notification_service.dart';
import 'core/services/quick_actions_service.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/appearance_provider.dart';
import 'core/theme/theme_provider.dart';
import 'core/providers/quick_entry_provider.dart';
import 'core/services/quick_entry_service.dart';
import 'core/services/quick_templates.dart';
import 'core/widgets/app_lock_gate.dart';
import 'core/utils/write_failure_notifier.dart';
import 'features/recurring/presentation/recurring_providers.dart';
import 'features/categories/presentation/providers/category_providers.dart';
import 'features/smart/data/place_reminder_service.dart';
import 'features/smart/presentation/smart_providers.dart';
import 'features/transactions/presentation/providers/history_provider.dart';
import 'core/providers/settings_sync.dart';

class DafMoneyApp extends ConsumerStatefulWidget {
  const DafMoneyApp({super.key});

  @override
  ConsumerState<DafMoneyApp> createState() => _DafMoneyAppState();
}

class _DafMoneyAppState extends ConsumerState<DafMoneyApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual(uidProvider, (prev, next) {
      if (prev != next) _runRecurring();
    });
    ref.listenManual(authTickProvider, (prev, next) => _runRecurring());
    ref.listenManual(uidProvider, (prev, next) {
      if (prev != next) ref.read(reminderProvider.notifier).sync();
    });
    ref.listenManual(uidProvider, (prev, next) {
      if (prev != next) ref.read(quickEntryProvider.notifier).sync();
    });
    ref.listenManual(uidProvider, (prev, next) {
      if (prev != null && prev != next) PlaceReminderService.clear();
    });
    ref.listenManual(uidProvider, (prev, next) {
      final sync = ref.read(settingsSyncProvider);
      if (next == null) {
        sync.stop();
      } else if (prev != next) {
        sync.start(next);
      }
    }, fireImmediately: true);
    ref.listenManual(recentHistoryProvider, (prev, next) {
      ref.read(missedProvider.notifier).sync();
    });
    ref.listenManual(categoryMapProvider, (prev, next) {});
    Future.microtask(() async {
      await PlaceReminderService.refresh();
      try {
        await NotificationService.init();
        await ref.read(reminderProvider.notifier).sync();
        await ref.read(missedProvider.notifier).sync();
      } catch (_) {}
      final router = ref.read(routerProvider);
      QuickActionsService.init(router);
      try {
        await QuickEntryService.init();
        await QuickTemplates.init();
        await ref.read(quickEntryProvider.notifier).sync();
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  DateTime? _monthAtPause;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      ref.read(settingsSyncProvider).push();
      final n = DateTime.now();
      _monthAtPause = DateTime(n.year, n.month);
    }
    if (state == AppLifecycleState.resumed) {
      _advanceMonthIfNeeded();
      ref.invalidate(recentHistoryRangeProvider);
      ref.read(missedProvider.notifier).sync();
      PlaceReminderService.refresh();
      _runRecurring();
    }
  }

  void _advanceMonthIfNeeded() {
    final before = _monthAtPause;
    if (before == null) return;
    final n = DateTime.now();
    if (DateTime(n.year, n.month) == before) return;
    if (ref.read(selectedMonthProvider) == before) {
      ref.read(selectedMonthProvider.notifier).reset();
    }
    _monthAtPause = null;
  }

  void _runRecurring() {
    final user = ref.read(firebaseAuthProvider).currentUser;
    if (user == null || !user.emailVerified) return;
    ref.read(recurringActionsProvider).processDue();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);
    final accent = ref.watch(accentProvider);
    final amoled = ref.watch(amoledProvider);
    final lightTheme = AppTheme.light(seed: accent);
    final darkTheme = AppTheme.dark(seed: accent, amoled: amoled);

    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        return MaterialApp.router(
          scaffoldMessengerKey: rootMessengerKey,
          title: AppConstants.appName,
          debugShowCheckedModeBanner: false,
          theme: accent == null && lightDynamic != null
              ? lightTheme.copyWith(colorScheme: lightDynamic)
              : lightTheme,
          darkTheme: accent == null && darkDynamic != null
              ? darkTheme.copyWith(
                  colorScheme: amoled
                      ? darkDynamic.copyWith(surface: Colors.black)
                      : darkDynamic,
                )
              : darkTheme,
          themeMode: themeMode,
          themeAnimationDuration: const Duration(milliseconds: 350),
          themeAnimationCurve: Curves.easeInOut,
          routerConfig: router,
          builder: (context, child) =>
              AppLockGate(child: child ?? const SizedBox.shrink()),
          locale: const Locale('id', 'ID'),
          supportedLocales: const [Locale('id', 'ID'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
        );
      },
    );
  }
}
