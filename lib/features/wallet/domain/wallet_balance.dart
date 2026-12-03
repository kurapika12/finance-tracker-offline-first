import '../../debt/data/models/debt_record_model.dart';
import '../../transaction/data/models/transaction_model.dart';
import '../../transfer/data/models/transfer_model.dart';
import '../data/models/wallet_model.dart';

/// Ringkasan saldo satu dompet.
///
/// Saldo dompet = saldo awal + pemasukan - pengeluaran
///                + transfer masuk - transfer keluar
///                + utang terhubung - piutang terhubung.
///
/// Saldo awal tidak pernah diperlakukan sebagai pemasukan; transfer tidak
/// pernah dihitung sebagai pemasukan/pengeluaran; dan catatan utang/piutang
/// juga tidak pernah masuk `income`/`expense` — dampaknya hanya melalui
/// `debtIn`/`debtOut` (lihat `docs/DECISIONS.md` ADR-010).
class WalletBalance {
  const WalletBalance({
    required this.wallet,
    required this.income,
    required this.expense,
    this.transferIn = 0,
    this.transferOut = 0,
    this.debtIn = 0,
    this.debtOut = 0,
  });

  final WalletModel wallet;
  final double income;
  final double expense;
  final double transferIn;
  final double transferOut;

  /// Utang terhubung ke dompet ini (peminjaman diterima → saldo bertambah).
  final double debtIn;

  /// Piutang terhubung ke dompet ini (uang dipinjamkan → saldo berkurang).
  final double debtOut;

  double get balance =>
      wallet.initialBalance +
      income -
      expense +
      transferIn -
      transferOut +
      debtIn -
      debtOut;
}

/// Hitung saldo satu dompet dari seluruh sumber transaksi (murni, tanpa Isar).
///
/// Catatan arsip ikut terhitung: arsip hanya menyembunyikan catatan dari
/// daftar aktif, uang yang sudah berpindah tetap harus tercermin di saldo.
WalletBalance calculateWalletBalance(
  WalletModel wallet,
  Iterable<TransactionModel> transactions, [
  Iterable<TransferModel> transfers = const [],
  Iterable<DebtRecord> debts = const [],
]) {
  return calculateWalletBalances(
    [wallet],
    transactions,
    transfers,
    debts,
  ).first;
}

/// Hitung saldo seluruh dompet dalam **satu kali** pemindaian per sumber
/// (dikelompokkan per `walletUuid`) — O(n+m+k+w), bukan O(w×(n+m+k)),
/// agar layar tetap ringan saat riwayat transaksi sudah puluhan ribu.
List<WalletBalance> calculateWalletBalances(
  Iterable<WalletModel> wallets,
  Iterable<TransactionModel> transactions, [
  Iterable<TransferModel> transfers = const [],
  Iterable<DebtRecord> debts = const [],
]) {
  final incomeByWallet = <String, double>{};
  final expenseByWallet = <String, double>{};
  for (final transaction in transactions) {
    final uuid = transaction.walletUuid;
    if (uuid == null) continue;
    if (transaction.type == TransactionType.income) {
      incomeByWallet[uuid] = (incomeByWallet[uuid] ?? 0) + transaction.amount;
    } else {
      expenseByWallet[uuid] = (expenseByWallet[uuid] ?? 0) + transaction.amount;
    }
  }

  final transferInByWallet = <String, double>{};
  final transferOutByWallet = <String, double>{};
  for (final transfer in transfers) {
    transferInByWallet[transfer.toWalletUuid] =
        (transferInByWallet[transfer.toWalletUuid] ?? 0) + transfer.amount;
    transferOutByWallet[transfer.fromWalletUuid] =
        (transferOutByWallet[transfer.fromWalletUuid] ?? 0) + transfer.amount;
  }

  // Utang masuk (debt) menambah saldo dompet penerima; piutang keluar
  // (receivable) mengurangi saldo dompet sumber. Catatan tanpa dompet tidak
  // masuk sama sekali.
  final debtInByWallet = <String, double>{};
  final debtOutByWallet = <String, double>{};
  for (final record in debts) {
    if (record.mode != DebtRecordMode.linkedWallet) continue;
    final uuid = record.walletUuid;
    if (uuid == null) continue;
    if (record.type == DebtType.debt) {
      debtInByWallet[uuid] = (debtInByWallet[uuid] ?? 0) + record.initialAmount;
    } else {
      debtOutByWallet[uuid] =
          (debtOutByWallet[uuid] ?? 0) + record.initialAmount;
    }
  }

  return wallets
      .map(
        (wallet) => WalletBalance(
          wallet: wallet,
          income: incomeByWallet[wallet.uuid] ?? 0,
          expense: expenseByWallet[wallet.uuid] ?? 0,
          transferIn: transferInByWallet[wallet.uuid] ?? 0,
          transferOut: transferOutByWallet[wallet.uuid] ?? 0,
          debtIn: debtInByWallet[wallet.uuid] ?? 0,
          debtOut: debtOutByWallet[wallet.uuid] ?? 0,
        ),
      )
      .toList(growable: false);
}

double calculateTotalWalletBalance(Iterable<WalletBalance> balances) {
  return balances.fold<double>(0, (total, item) => total + item.balance);
}
