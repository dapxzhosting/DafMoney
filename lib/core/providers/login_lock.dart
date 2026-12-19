import 'package:flutter_riverpod/flutter_riverpod.dart';

final loginLockPendingProvider = StateProvider<bool>((ref) => false);

final loginLockRequestProvider = StateProvider<int>((ref) => 0);
