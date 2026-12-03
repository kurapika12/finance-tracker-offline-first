import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/transfer_model.dart';
import '../../data/repositories/transfer_repository_provider.dart';

class TransferListNotifier extends AsyncNotifier<List<TransferModel>> {
  @override
  Future<List<TransferModel>> build() async {
    final repo = await ref.watch(transferRepositoryProvider.future);
    return repo.getAllTransfers();
  }

  Future<void> add(TransferModel transfer) async {
    final repo = await ref.read(transferRepositoryProvider.future);
    await repo.addTransfer(transfer);
    ref.invalidateSelf();
    await future;
  }

  Future<void> updateTransfer(TransferModel transfer) async {
    final repo = await ref.read(transferRepositoryProvider.future);
    await repo.updateTransfer(transfer);
    ref.invalidateSelf();
    await future;
  }

  Future<void> delete(String uuid) async {
    final repo = await ref.read(transferRepositoryProvider.future);
    await repo.deleteTransfer(uuid);
    ref.invalidateSelf();
    await future;
  }

  Future<void> restore(TransferModel transfer) async {
    final repo = await ref.read(transferRepositoryProvider.future);
    final copy = TransferModel()
      ..uuid = transfer.uuid
      ..fromWalletUuid = transfer.fromWalletUuid
      ..toWalletUuid = transfer.toWalletUuid
      ..amount = transfer.amount
      ..date = transfer.date
      ..note = transfer.note
      ..createdAt = transfer.createdAt
      ..updatedAt = DateTime.now();
    await repo.addTransfer(copy);
    ref.invalidateSelf();
    await future;
  }
}

final transferListProvider =
    AsyncNotifierProvider<TransferListNotifier, List<TransferModel>>(
      TransferListNotifier.new,
    );
