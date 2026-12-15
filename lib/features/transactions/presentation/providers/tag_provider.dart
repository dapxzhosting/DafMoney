import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/tags.dart';
import 'history_provider.dart';

final tagSuggestionsProvider = Provider.autoDispose<List<String>>(
  (ref) => topTags(ref.watch(recentHistoryProvider)),
);
