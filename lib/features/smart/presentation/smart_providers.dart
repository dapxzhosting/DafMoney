import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/session_providers.dart';
import '../../../core/providers/shared_prefs_provider.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/utils/formatters.dart';
import '../../categories/presentation/category_style.dart';
import '../../categories/presentation/providers/category_providers.dart';
import '../../recurring/presentation/recurring_providers.dart';
import '../../transactions/presentation/providers/history_provider.dart';
import '../../transactions/presentation/providers/transaction_providers.dart';
import '../domain/habit_detector.dart';

const _missedKey = 'smart_missed_enabled';
const _missedHourKey = 'smart_missed_hour';
const _dismissedKey = 'smart_routine_dismissed';
const _missedId = 1100;

class MissedSettings {
  const MissedSettings(this.enabled, this.hour);

  final bool enabled;
  final int hour;
}

class MissedNotifier extends Notifier<MissedSettings> {
  @override
  MissedSettings build() {
    final prefs = ref.read(sharedPrefsProvider);
    return MissedSettings(
      prefs.getBool(_missedKey) ?? true,
      prefs.getInt(_missedHourKey) ?? 19,
    );
  }

  Future<void> set({bool? enabled, int? hour}) async {
    state = MissedSettings(enabled ?? state.enabled, hour ?? state.hour);
    final prefs = ref.read(sharedPrefsProvider);
    await prefs.setBool(_missedKey, state.enabled);
    await prefs.setInt(_missedHourKey, state.hour);
    await sync();
  }

  Future<void> sync() async {
    try {
      final active = state.enabled && ref.read(uidProvider) != null;
      final range = ref.read(recentHistoryRangeProvider);
      if (active && !ref.read(transactionsByRangeProvider(range)).hasValue) {
        return;
      }
      for (var i = 0; i < 2; i++) {
        await NotificationService.cancel(_missedId + i);
      }
      if (!active) return;
      final history = ref.read(recentHistoryProvider);
      final cats = ref.read(categoryMapProvider);
      final now = DateTime.now();
      for (var i = 0; i < 2; i++) {
        final day = DateTime(now.year, now.month, now.day + i);
        final habit = detectMissed(history: history, day: day);
        if (habit == null) continue;
        final label = habit.note.isEmpty
            ? resolveCategory(cats, habit.categoryId).name
            : habit.note;
        await NotificationService.scheduleOnce(
          id: _missedId + i,
          title: 'Ada yang lupa dicatat?',
          body: '$label belum dicatat. Biasanya ${Fmt.rupiah(habit.amount)}.',
          when: DateTime(day.year, day.month, day.day, state.hour),
        );
      }
    } catch (_) {}
  }
}

final missedProvider = NotifierProvider<MissedNotifier, MissedSettings>(
  MissedNotifier.new,
);

class DismissedNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() =>
      (ref.read(sharedPrefsProvider).getStringList(_dismissedKey) ?? const [])
          .toSet();

  Future<void> add(String key) async {
    state = {...state, key};
    await ref
        .read(sharedPrefsProvider)
        .setStringList(_dismissedKey, state.toList());
  }
}

final dismissedProvider = NotifierProvider<DismissedNotifier, Set<String>>(
  DismissedNotifier.new,
);

final routineSuggestionsProvider =
    Provider.autoDispose<List<RoutineSuggestion>>((ref) {
      final recurring = ref.watch(recurringListProvider).valueOrNull;
      if (recurring == null) return const [];
      return detectRoutines(
        history: ref.watch(recentHistoryProvider),
        existing: recurring,
        dismissed: ref.watch(dismissedProvider),
        today: DateTime.now(),
      );
    });
