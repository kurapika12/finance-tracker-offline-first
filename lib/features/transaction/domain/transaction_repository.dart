import '../data/models/transaction_model.dart';

abstract class TransactionRepository {
  Future<void> addTransaction(TransactionModel transaction);
  Future<void> updateTransaction(TransactionModel transaction);
  Future<void> updateSyncStatus(String uuid, SyncStatus status);
  Future<void> deleteTransaction(String uuid);
  Future<List<TransactionModel>> getAllTransactions();
  Future<List<TransactionModel>> getPendingTransactions();
  Future<TransactionModel?> getByUuid(String uuid);
  Future<int> importTransactions(List<TransactionModel> remote);
}
