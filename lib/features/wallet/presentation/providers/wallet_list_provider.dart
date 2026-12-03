import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/wallet_model.dart';
import '../../data/repositories/wallet_repository_provider.dart';

class WalletListNotifier extends AsyncNotifier<List<WalletModel>> {
  @override
  Future<List<WalletModel>> build() async {
    final repo = await ref.watch(walletRepositoryProvider.future);
    return repo.getWallets(includeArchived: true);
  }

  Future<void> addWallet(WalletModel wallet) async {
    final repo = await ref.read(walletRepositoryProvider.future);
    await repo.addWallet(wallet);
    ref.invalidateSelf();
    await future;
  }

  Future<void> updateWallet(WalletModel wallet) async {
    final repo = await ref.read(walletRepositoryProvider.future);
    await repo.updateWallet(wallet);
    ref.invalidateSelf();
    await future;
  }

  Future<void> archiveWallet(String uuid) async {
    final repo = await ref.read(walletRepositoryProvider.future);
    await repo.archiveWallet(uuid);
    ref.invalidateSelf();
    await future;
  }

  Future<void> unarchiveWallet(String uuid) async {
    final repo = await ref.read(walletRepositoryProvider.future);
    await repo.unarchiveWallet(uuid);
    ref.invalidateSelf();
    await future;
  }

  Future<void> setDefaultWallet(String uuid) async {
    final repo = await ref.read(walletRepositoryProvider.future);
    await repo.setDefaultWallet(uuid);
    ref.invalidateSelf();
    await future;
  }
}

final walletListProvider =
    AsyncNotifierProvider<WalletListNotifier, List<WalletModel>>(
      WalletListNotifier.new,
    );

/// Hanya dompet yang belum diarsipkan, dipakai form transaksi & pemilih default.
final activeWalletsProvider = Provider<AsyncValue<List<WalletModel>>>((ref) {
  return ref
      .watch(walletListProvider)
      .whenData(
        (wallets) => wallets.where((wallet) => !wallet.isArchived).toList(),
      );
});

/// Dompet default aktif; fallback ke dompet aktif pertama.
final defaultWalletProvider = Provider<AsyncValue<WalletModel?>>((ref) {
  return ref.watch(walletListProvider).whenData((wallets) {
    for (final wallet in wallets) {
      if (wallet.isDefault && !wallet.isArchived) return wallet;
    }
    for (final wallet in wallets) {
      if (!wallet.isArchived) return wallet;
    }
    return null;
  });
});
