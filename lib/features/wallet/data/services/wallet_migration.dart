import 'package:isar_community/isar.dart';
import 'package:uuid/uuid.dart';
import '../../../transaction/data/models/transaction_model.dart';
import '../models/wallet_model.dart';

/// Migrasi data lama ke fondasi Multi-Wallet.
///
/// Isar 3.3.2 tidak menyediakan callback migrasi eksplisit; perubahan schema
/// aditif (koleksi baru / properti nullable baru) ditangani otomatis saat
/// database dibuka. Migrasi data di bawah ini dijalankan sekali setelah
/// database siap dan bersifat idempotent.
class WalletMigration {
  static const defaultWalletName = 'Dompet Utama';

  /// Hubungkan seluruh transaksi lama (walletUuid == null) ke dompet default.
  ///
  /// Saldo awal dompet default sengaja diisi 0 agar saldo lama tidak dihitung
  /// dua kali: saldo dompet = saldo awal + pemasukan - pengeluaran, dan seluruh
  /// pemasukan/pengeluaran lama sudah ikut terhitung lewat transaksi.
  static Future<int> run(Isar isar) async {
    final orphanCount = await isar.transactionModels
        .filter()
        .walletUuidIsNull()
        .count();
    if (orphanCount == 0) return 0;

    final wallet = await ensureActiveWallet(isar);
    var migrated = 0;
    await isar.writeTxn(() async {
      final orphans = await isar.transactionModels
          .filter()
          .walletUuidIsNull()
          .findAll();
      for (final transaction in orphans) {
        transaction.walletUuid = wallet.uuid;
      }
      await isar.transactionModels.putAll(orphans);
      migrated = orphans.length;
    });
    return migrated;
  }

  /// Kembalikan dompet aktif (default diprioritaskan). Jika belum ada sama
  /// sekali, buat dompet default baru dengan saldo awal 0.
  static Future<WalletModel> ensureActiveWallet(Isar isar) async {
    final wallets = await isar.walletModels.where().findAll();
    final activeDefault = _firstWhere(
      wallets,
      (wallet) => wallet.isDefault && !wallet.isArchived,
    );
    if (activeDefault != null) return activeDefault;

    final active = _firstWhere(wallets, (wallet) => !wallet.isArchived);
    if (active != null) return active;

    final now = DateTime.now();
    final wallet = WalletModel()
      ..uuid = const Uuid().v4()
      ..name = defaultWalletName
      ..type = WalletType.other
      ..initialBalance = 0
      ..isDefault = true
      ..isArchived = false
      ..createdAt = now
      ..updatedAt = now;
    await isar.writeTxn(() async {
      await isar.walletModels.put(wallet);
    });
    return wallet;
  }

  static WalletModel? _firstWhere(
    Iterable<WalletModel> wallets,
    bool Function(WalletModel) test,
  ) {
    for (final wallet in wallets) {
      if (test(wallet)) return wallet;
    }
    return null;
  }
}
