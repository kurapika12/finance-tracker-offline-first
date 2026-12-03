import 'package:isar_community/isar.dart';
import '../../domain/wallet_repository.dart';
import '../models/wallet_model.dart';

class WalletRepositoryImpl implements WalletRepository {
  final Isar isar;

  WalletRepositoryImpl(this.isar);

  @override
  Future<List<WalletModel>> getWallets({bool includeArchived = false}) async {
    final wallets = await isar.walletModels.where().sortByCreatedAt().findAll();
    final result = includeArchived
        ? wallets
        : wallets.where((wallet) => !wallet.isArchived).toList();
    result.sort((a, b) {
      if (a.isDefault != b.isDefault) return a.isDefault ? -1 : 1;
      return a.createdAt.compareTo(b.createdAt);
    });
    return result;
  }

  @override
  Future<WalletModel?> getByUuid(String uuid) {
    return isar.walletModels.filter().uuidEqualTo(uuid).findFirst();
  }

  @override
  Future<WalletModel?> getDefaultWallet() async {
    final wallets = await isar.walletModels.where().findAll();
    return _firstWhere(
          wallets,
          (wallet) => wallet.isDefault && !wallet.isArchived,
        ) ??
        _firstWhere(wallets, (wallet) => !wallet.isArchived);
  }

  @override
  Future<void> addWallet(WalletModel wallet) async {
    await isar.writeTxn(() async {
      final count = await isar.walletModels.count();
      if (count == 0) wallet.isDefault = true;
      if (wallet.isDefault) {
        await _clearDefaultExcept(wallet.uuid);
      }
      wallet.updatedAt = DateTime.now();
      await isar.walletModels.put(wallet);
    });
  }

  @override
  Future<void> updateWallet(WalletModel wallet) async {
    await isar.writeTxn(() async {
      wallet.updatedAt = DateTime.now();
      if (wallet.isDefault) {
        await _clearDefaultExcept(wallet.uuid);
      }
      await isar.walletModels.put(wallet);
    });
  }

  @override
  Future<void> archiveWallet(String uuid) async {
    await isar.writeTxn(() async {
      final target = await isar.walletModels
          .filter()
          .uuidEqualTo(uuid)
          .findFirst();
      if (target == null || target.isArchived) return;

      final activeCount = await isar.walletModels
          .filter()
          .isArchivedEqualTo(false)
          .count();
      if (activeCount <= 1) {
        throw StateError('Minimal satu dompet aktif harus tersedia.');
      }

      final wasDefault = target.isDefault;
      target
        ..isArchived = true
        ..isDefault = false
        ..updatedAt = DateTime.now();
      await isar.walletModels.put(target);

      if (wasDefault) {
        final next = await isar.walletModels
            .filter()
            .isArchivedEqualTo(false)
            .sortByCreatedAt()
            .findFirst();
        if (next != null) {
          next
            ..isDefault = true
            ..updatedAt = DateTime.now();
          await isar.walletModels.put(next);
        }
      }
    });
  }

  @override
  Future<void> unarchiveWallet(String uuid) async {
    await isar.writeTxn(() async {
      final target = await isar.walletModels
          .filter()
          .uuidEqualTo(uuid)
          .findFirst();
      if (target == null || !target.isArchived) return;

      target
        ..isArchived = false
        ..updatedAt = DateTime.now();
      await isar.walletModels.put(target);

      final hasDefault = await isar.walletModels
          .filter()
          .isDefaultEqualTo(true)
          .and()
          .isArchivedEqualTo(false)
          .count();
      if (hasDefault == 0) {
        target
          ..isDefault = true
          ..updatedAt = DateTime.now();
        await isar.walletModels.put(target);
      }
    });
  }

  @override
  Future<void> setDefaultWallet(String uuid) async {
    await isar.writeTxn(() async {
      final target = await isar.walletModels
          .filter()
          .uuidEqualTo(uuid)
          .findFirst();
      if (target == null) return;
      if (target.isArchived) {
        throw StateError(
          'Dompet yang diarsipkan tidak bisa dijadikan default.',
        );
      }

      final wallets = await isar.walletModels.where().findAll();
      for (final wallet in wallets) {
        final shouldBeDefault = wallet.uuid == uuid;
        if (wallet.isDefault != shouldBeDefault) {
          wallet
            ..isDefault = shouldBeDefault
            ..updatedAt = DateTime.now();
          await isar.walletModels.put(wallet);
        }
      }
    });
  }

  Future<void> _clearDefaultExcept(String uuid) async {
    final wallets = await isar.walletModels
        .filter()
        .isDefaultEqualTo(true)
        .findAll();
    for (final wallet in wallets) {
      if (wallet.uuid == uuid) continue;
      wallet
        ..isDefault = false
        ..updatedAt = DateTime.now();
      await isar.walletModels.put(wallet);
    }
  }

  WalletModel? _firstWhere(
    Iterable<WalletModel> wallets,
    bool Function(WalletModel) test,
  ) {
    for (final wallet in wallets) {
      if (test(wallet)) return wallet;
    }
    return null;
  }
}
