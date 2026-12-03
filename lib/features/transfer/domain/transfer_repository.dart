import '../data/models/transfer_model.dart';

abstract class TransferRepository {
  Future<void> addTransfer(TransferModel transfer);
  Future<void> updateTransfer(TransferModel transfer);
  Future<void> deleteTransfer(String uuid);
  Future<List<TransferModel>> getAllTransfers();
  Future<TransferModel?> getByUuid(String uuid);
}
