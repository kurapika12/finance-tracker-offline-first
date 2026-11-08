import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/preferences/shared_preferences_provider.dart';

const _lastSyncKey = 'duitku_last_sync_at';

class SyncStatusState {
  const SyncStatusState({this.isSyncing = false, this.lastSyncAt});

  final bool isSyncing;
  final DateTime? lastSyncAt;

  SyncStatusState copyWith({bool? isSyncing}) {
    return SyncStatusState(
      isSyncing: isSyncing ?? this.isSyncing,
      lastSyncAt: lastSyncAt,
    );
  }
}

class SyncStatusNotifier extends AsyncNotifier<SyncStatusState> {
  @override
  Future<SyncStatusState> build() async {
    final prefs = await ref.watch(sharedPreferencesProvider.future);
    final millis = prefs.getInt(_lastSyncKey);
    return SyncStatusState(
      lastSyncAt: millis == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(millis),
    );
  }

  Future<void> startSync() async {
    await future;
    final current = state.valueOrNull ?? const SyncStatusState();
    state = AsyncData(current.copyWith(isSyncing: true));
  }

  Future<void> finishSync({required bool success}) async {
    await future;
    final current = state.valueOrNull ?? const SyncStatusState();
    if (!success) {
      state = AsyncData(current.copyWith(isSyncing: false));
      return;
    }
    final now = DateTime.now();
    final prefs = await ref.read(sharedPreferencesProvider.future);
    await prefs.setInt(_lastSyncKey, now.millisecondsSinceEpoch);
    state = AsyncData(SyncStatusState(isSyncing: false, lastSyncAt: now));
  }

  Future<void> markSynced() async {
    await future;
    final current = state.valueOrNull ?? const SyncStatusState();
    final now = DateTime.now();
    final prefs = await ref.read(sharedPreferencesProvider.future);
    await prefs.setInt(_lastSyncKey, now.millisecondsSinceEpoch);
    state = AsyncData(
      SyncStatusState(isSyncing: current.isSyncing, lastSyncAt: now),
    );
  }
}

final syncStatusProvider =
    AsyncNotifierProvider<SyncStatusNotifier, SyncStatusState>(
      SyncStatusNotifier.new,
    );
