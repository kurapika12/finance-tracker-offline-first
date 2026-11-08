import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'shared_preferences_provider.dart';

const _balanceVisibleKey = 'duitku_balance_visible';

class BalanceVisibilityNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final prefs = await ref.watch(sharedPreferencesProvider.future);
    return prefs.getBool(_balanceVisibleKey) ?? true;
  }

  Future<void> toggle() async {
    await future;
    final next = !(state.valueOrNull ?? true);
    state = AsyncData(next);
    final prefs = await ref.read(sharedPreferencesProvider.future);
    await prefs.setBool(_balanceVisibleKey, next);
  }
}

final balanceVisibilityProvider =
    AsyncNotifierProvider<BalanceVisibilityNotifier, bool>(
      BalanceVisibilityNotifier.new,
    );
