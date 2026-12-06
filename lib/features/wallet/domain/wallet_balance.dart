import '../../debt/data/models/debt_payment_model.dart';
import '../../debt/data/models/debt_record_model.dart';
import '../../transaction/data/models/transaction_model.dart';
import '../../transfer/data/models/transfer_model.dart';
import '../data/models/wallet_model.dart';

/// Ringkasan saldo satu dompet.
///
/// Saldo dompet = saldo awal + pemasukan - pengeluaran
///                + transfer masuk - transfer keluar
///                + utang terhubung - piutang terhubung
///                + pembayaran piutang terhubung - pembayaran utang terhubung.
///
/// Saldo awal tidak pernah diperlakukan sebagai pemasukan; transfer tidak
/// pernah dihitung sebagai pemasukan/pengeluaran; catatan utang/piutang dan
/// pembayarannya juga tidak pernah masuk `income`/`expense` — dampaknya
/// hanya melalui `debtIn`/`debtOut`/`debtPaymentIn`/`debtPaymentOut`
/// (lihat `docs/DECISIONS.md` ADR-010 & ADR-014).
class WalletBalance {
  const WalletBalance({
    required this.wallet,
    required this.income,
    required this.expense,
    this.transferIn = 0,
    this.transferOut = 0,
    this.debtIn = 0,
    this.debtOut = 0,
    this.debtPaymentIn = 0,
    this.debtPaymentOut = 0,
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

  /// Pembayaran piutang **terhubung** ke dompet ini (penerimaan → bertambah).
  ///
  /// Hanya pembayaran ber-`DebtPaymentMode.linkedWallet`; yang tanpa dompet
  /// tidak pernah menyentuh saldo.
  final double debtPaymentIn;

  /// Pembayaran utang **terhubung** ke dompet ini (dibayarkan → berkurang).
  final double debtPaymentOut;

  double get balance =>
      wallet.initialBalance +
      income -
      expense +
      transferIn -
      transferOut +
      debtIn -
      debtOut +
      debtPaymentIn -
      debtPaymentOut;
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
  Iterable<DebtPayment> payments = const [],
]) {
  return calculateWalletBalances(
    [wallet],
    transactions,
    transfers,
    debts,
    payments,
  ).first;
}

/// Hitung saldo seluruh dompet dalam **satu kali** pemindaian per sumber
/// (dikelompokkan per `walletUuid`) — O(n+m+k+w+p), bukan O(w×(n+m+k+w+p)),
/// agar layar tetap ringan saat riwayat transaksi sudah puluhan ribu.
List<WalletBalance> calculateWalletBalances(
  Iterable<WalletModel> wallets,
  Iterable<TransactionModel> transactions, [
  Iterable<TransferModel> transfers = const [],
  Iterable<DebtRecord> debts = const [],
  Iterable<DebtPayment> payments = const [],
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

  // Pembayaran terhubung: membayar utang mengurangi saldo dompet sumber;
  // menerima pembayaran piutang menambah saldo dompet tujuan. Pembayaran
  // tanpa dompet tidak menyentuh saldo sama sekali. Jenis dampak diambil
  // dari jenis catatan induknya (utang vs piutang).
  final recordTypeByUuid = <String, DebtType>{
    for (final record in debts) record.uuid: record.type,
  };
  final paymentInByWallet = <String, double>{};
  final paymentOutByWallet = <String, double>{};
  for (final payment in payments) {
    if (payment.mode != DebtPaymentMode.linkedWallet) continue;
    final uuid = payment.walletUuid;
    if (uuid == null) continue;
    final recordType = recordTypeByUuid[payment.debtRecordUuid];
    if (recordType == null) continue;
    if (recordType == DebtType.debt) {
      paymentOutByWallet[uuid] =
          (paymentOutByWallet[uuid] ?? 0) + payment.amount;
    } else {
      paymentInByWallet[uuid] = (paymentInByWallet[uuid] ?? 0) + payment.amount;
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
          debtPaymentIn: paymentInByWallet[wallet.uuid] ?? 0,
          debtPaymentOut: paymentOutByWallet[wallet.uuid] ?? 0,
        ),
      )
      .toList(growable: false);
}

double calculateTotalWalletBalance(Iterable<WalletBalance> balances) {
  return balances.fold<double>(0, (total, item) => total + item.balance);
}
