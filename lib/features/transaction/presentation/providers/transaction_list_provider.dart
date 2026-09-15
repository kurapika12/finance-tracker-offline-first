import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/transaction_model.dart';
import '../../data/repositories/transaction_repository_provider.dart';
import '../../data/services/sync_service_provider.dart';
import '../../../../core/network/connectivity_provider.dart';

class TransactionListNotifier extends AsyncNotifier<List<TransactionModel>> {
  /// UUID yang sedang dalam proses sync. Mencegah dua POST bersamaan
  /// untuk uuid yang sama (penyebab duplikat di Sheet).
  final Set<String> _inFlight = {};
  bool _retryRunning = false;
  bool _retryScheduled = false;

  @override
  Future<List<TransactionModel>> build() async {
    final repo = await ref.watch(transactionRepositoryProvider.future);
    ref.listen(isOnlineProvider, (previous, next) {
      if (next.valueOrNull == true) {
        _scheduleRetry();
      }
    });
    // Retry sisa pending saat pertama dibuka, jalan di background.
    _scheduleRetry();
    return repo.getAllTransactions();
  }

  /// Jadwalkan retry sekali saja; aman dipanggil dari tiap rebuild.
  void _scheduleRetry() {
    if (_retryScheduled) return;
    _retryScheduled = true;
    unawaited(
      Future(() async {
        await Future<void>.delayed(Duration.zero);
        _retryScheduled = false;
        await retryPending();
      }),
    );
  }

  /// Satu-satunya pintu sync per uuid. Mengembalikan true jika status berubah.
  Future<bool> _syncOne(String uuid) async {
    if (_inFlight.contains(uuid)) return false;
    _inFlight.add(uuid);
    try {
      final isOnline = await ref.read(connectivityServiceProvider).isOnline();
      if (!isOnline) return false;

      final repo = await ref.read(transactionRepositoryProvider.future);
      final fresh = await repo.getByUuid(uuid);
      // Keburu dihapus, atau sudah synced oleh jalur lain.
      if (fresh == null || fresh.syncStatus == SyncStatus.synced) return false;

      final success = await ref
          .read(syncServiceProvider)
          .syncTransaction(fresh);

      await repo.updateSyncStatus(
        uuid,
        success ? SyncStatus.synced : SyncStatus.failed,
      );
      return true;
    } finally {
      _inFlight.remove(uuid);
    }
  }

  Future<void> _trySync(TransactionModel transaction) async {
    final changed = await _syncOne(transaction.uuid);
    if (changed) ref.invalidateSelf();
  }

  Future<void> add(TransactionModel transaction) async {
    final repo = await ref.read(transactionRepositoryProvider.future);
    await repo.addTransaction(transaction);
    ref.invalidateSelf();
    await future;
    // Sync jalan di background, tidak menghalangi UI
    unawaited(_trySync(transaction));
  }

  Future<void> updateTransaction(TransactionModel transaction) async {
    // Wajib tandai pending: _syncOne melewatkan yang statusnya synced.
    // Tanpa ini, hasil edit tidak pernah di-POST ke Sheet.
    transaction.syncStatus = SyncStatus.pending;
    final repo = await ref.read(transactionRepositoryProvider.future);
    await repo.updateTransaction(transaction);
    ref.invalidateSelf();
    await future;
    unawaited(_trySync(transaction));
  }

  Future<void> delete(String uuid) async {
    final repo = await ref.read(transactionRepositoryProvider.future);
    await repo.deleteTransaction(uuid);
    ref.invalidateSelf();
    await future;
    unawaited(_trySyncDelete(uuid));
  }

  Future<void> restore(TransactionModel transaction) async {
    final repo = await ref.read(transactionRepositoryProvider.future);
    final copy = TransactionModel()
      ..uuid = transaction.uuid
      ..type = transaction.type
      ..amount = transaction.amount
      ..category = transaction.category
      ..note = transaction.note
      ..date = transaction.date
      ..syncStatus = SyncStatus.pending
      ..createdAt = transaction.createdAt
      ..updatedAt = DateTime.now();
    await repo.addTransaction(copy);
    ref.invalidateSelf();
    await future;
    unawaited(_trySync(copy));
  }

  /// Sync ulang semua yang masih pending/failed. Aman dipanggil berulang.
  /// Hanya refresh UI jika ada status yang berubah.
  Future<void> retryPending() async {
    if (_retryRunning) return;
    _retryRunning = true;
    try {
      final isOnline = await ref.read(connectivityServiceProvider).isOnline();
      if (!isOnline) return;

      final repo = await ref.read(transactionRepositoryProvider.future);
      final pending = await repo.getPendingTransactions();
      var changed = false;
      for (final t in pending) {
        if (await _syncOne(t.uuid)) changed = true;
      }
      if (changed) ref.invalidateSelf();
    } finally {
      _retryRunning = false;
    }
  }

  Future<int> pendingCount() async {
    final repo = await ref.read(transactionRepositoryProvider.future);
    return (await repo.getPendingTransactions()).length;
  }

  Future<void> _trySyncDelete(String uuid) async {
    final isOnline = await ref.read(connectivityServiceProvider).isOnline();
    if (!isOnline) return;

    await ref.read(syncServiceProvider).syncDelete(uuid);
  }
}

final transactionListProvider =
    AsyncNotifierProvider<TransactionListNotifier, List<TransactionModel>>(
      TransactionListNotifier.new,
    );
