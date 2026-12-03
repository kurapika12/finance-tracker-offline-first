import '../data/models/wallet_model.dart';

abstract class WalletRepository {
  Future<List<WalletModel>> getWallets({bool includeArchived = false});
  Future<WalletModel?> getByUuid(String uuid);
  Future<WalletModel?> getDefaultWallet();
  Future<void> addWallet(WalletModel wallet);
  Future<void> updateWallet(WalletModel wallet);
  Future<void> archiveWallet(String uuid);
  Future<void> unarchiveWallet(String uuid);
  Future<void> setDefaultWallet(String uuid);
}
