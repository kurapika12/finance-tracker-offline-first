import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../debt/presentation/providers/debt_list_provider.dart';
import '../../../debt/presentation/providers/debt_payment_list_provider.dart';
import '../../../transaction/presentation/providers/transaction_list_provider.dart';
import '../../../transfer/presentation/providers/transfer_list_provider.dart';
import '../../domain/wallet_balance.dart';
import 'wallet_list_provider.dart';

/// Gabungan daftar dompet + transaksi + transfer + utang/piutang +
/// pembayaran utang/piutang menjadi saldo per dompet.
///
/// Satu-satunya sumber perhitungan saldo: tidak ada saldo yang disimpan
/// terpisah di model lain sehingga tidak mungkin inkonsisten.
final walletBalancesProvider = Provider<AsyncValue<List<WalletBalance>>>((ref) {
  final walletsAsync = ref.watch(walletListProvider);
  final transactionsAsync = ref.watch(transactionListProvider);
  final transfersAsync = ref.watch(transferListProvider);
  final debtsAsync = ref.watch(debtListProvider);
  final paymentsAsync = ref.watch(debtPaymentListProvider);

  if (walletsAsync.hasError) {
    return AsyncValue.error(
      walletsAsync.error!,
      walletsAsync.stackTrace ?? StackTrace.current,
    );
  }
  if (transactionsAsync.hasError) {
    return AsyncValue.error(
      transactionsAsync.error!,
      transactionsAsync.stackTrace ?? StackTrace.current,
    );
  }
  if (transfersAsync.hasError) {
    return AsyncValue.error(
      transfersAsync.error!,
      transfersAsync.stackTrace ?? StackTrace.current,
    );
  }
  if (debtsAsync.hasError) {
    return AsyncValue.error(
      debtsAsync.error!,
      debtsAsync.stackTrace ?? StackTrace.current,
    );
  }
  if (paymentsAsync.hasError) {
    return AsyncValue.error(
      paymentsAsync.error!,
      paymentsAsync.stackTrace ?? StackTrace.current,
    );
  }
  if (!walletsAsync.hasValue ||
      !transactionsAsync.hasValue ||
      !transfersAsync.hasValue ||
      !debtsAsync.hasValue ||
      !paymentsAsync.hasValue) {
    return const AsyncValue.loading();
  }

  return AsyncValue.data(
    calculateWalletBalances(
      walletsAsync.requireValue,
      transactionsAsync.requireValue,
      transfersAsync.requireValue,
      debtsAsync.requireValue,
      paymentsAsync.requireValue,
    ),
  );
});
