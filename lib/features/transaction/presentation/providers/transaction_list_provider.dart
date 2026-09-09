import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/transaction_model.dart';
import '../../data/repositories/transaction_repository_provider.dart';
import '../../data/services/sync_service_provider.dart';
import '../../../../core/network/connectivity_provider.dart';

class TransactionListNotifier extends AsyncNotifier<List<TransactionModel>> {
  @override
  Future<List<TransactionModel>> build() async {
    final repo = await ref.watch(transactionRepositoryProvider.future);
    return repo.getAllTransactions();
  }

  Future<void> _trySync(TransactionModel transaction) async {
    final isOnline = await ref.read(connectivityServiceProvider).isOnline();
    if (!isOnline) return;

    final repo = await ref.read(transactionRepositoryProvider.future);
    final success = await ref
        .read(syncServiceProvider)
        .syncTransaction(transaction);

    if (success) {
      transaction.syncStatus = SyncStatus.synced;
      await repo.updateTransaction(transaction);
    } else {
      transaction.syncStatus = SyncStatus.failed;
      await repo.updateTransaction(transaction);
    }
  }

  Future<void> add(TransactionModel transaction) async {
    final repo = await ref.read(transactionRepositoryProvider.future);
    await repo.addTransaction(transaction);
    await _trySync(transaction);
    ref.invalidateSelf();
    await future;
  }

  Future<void> updateTransaction(TransactionModel transaction) async {
    final repo = await ref.read(transactionRepositoryProvider.future);
    await repo.updateTransaction(transaction);
    await _trySync(transaction);
    ref.invalidateSelf();
    await future;
  }

  Future<void> delete(String uuid) async {
    final repo = await ref.read(transactionRepositoryProvider.future);
    await repo.deleteTransaction(uuid);
    ref.invalidateSelf();
    await future;
  }
}

final transactionListProvider =
    AsyncNotifierProvider<TransactionListNotifier, List<TransactionModel>>(
      TransactionListNotifier.new,
    );
