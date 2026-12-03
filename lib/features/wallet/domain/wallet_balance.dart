import '../../transaction/data/models/transaction_model.dart';
import '../../transfer/data/models/transfer_model.dart';
import '../data/models/wallet_model.dart';

/// Ringkasan saldo satu dompet.
///
/// Saldo dompet = saldo awal + pemasukan - pengeluaran
///                + transfer masuk - transfer keluar.
///
/// Saldo awal tidak pernah diperlakukan sebagai pemasukan, dan transfer tidak
/// pernah dihitung sebagai pemasukan/pengeluaran.
class WalletBalance {
  const WalletBalance({
    required this.wallet,
    required this.income,
    required this.expense,
    this.transferIn = 0,
    this.transferOut = 0,
  });

  final WalletModel wallet;
  final double income;
  final double expense;
  final double transferIn;
  final double transferOut;

  double get balance =>
      wallet.initialBalance + income - expense + transferIn - transferOut;
}

WalletBalance calculateWalletBalance(
  WalletModel wallet,
  Iterable<TransactionModel> transactions, [
  Iterable<TransferModel> transfers = const [],
]) {
  var income = 0.0;
  var expense = 0.0;
  for (final transaction in transactions) {
    if (transaction.walletUuid != wallet.uuid) continue;
    if (transaction.type == TransactionType.income) {
      income += transaction.amount;
    } else {
      expense += transaction.amount;
    }
  }

  var transferIn = 0.0;
  var transferOut = 0.0;
  for (final transfer in transfers) {
    if (transfer.toWalletUuid == wallet.uuid) transferIn += transfer.amount;
    if (transfer.fromWalletUuid == wallet.uuid) transferOut += transfer.amount;
  }

  return WalletBalance(
    wallet: wallet,
    income: income,
    expense: expense,
    transferIn: transferIn,
    transferOut: transferOut,
  );
}

List<WalletBalance> calculateWalletBalances(
  Iterable<WalletModel> wallets,
  Iterable<TransactionModel> transactions, [
  Iterable<TransferModel> transfers = const [],
]) {
  final txList = transactions.toList(growable: false);
  final transferList = transfers.toList(growable: false);
  return wallets
      .map((wallet) => calculateWalletBalance(wallet, txList, transferList))
      .toList(growable: false);
}

double calculateTotalWalletBalance(Iterable<WalletBalance> balances) {
  return balances.fold<double>(0, (total, item) => total + item.balance);
}
