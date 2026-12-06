import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../debt/domain/debt_status.dart';
import 'debt_list_provider.dart';
import 'debt_payment_list_provider.dart';

/// Ringkasan sisa utang/piutang (catatan **aktif**, setelah seluruh
/// pembayaran valid dikurangi) untuk Dashboard & Analisa.
///
/// Satu-satunya sumber ringkasan utang/piutang di luar halaman Utang &
/// Piutang sendiri — mengulang perhitungan di tempat lain dilarang
/// (lihat `docs/DECISIONS.md` ADR-017).
final debtSummaryProvider = Provider<AsyncValue<DebtSummary>>((ref) {
  final recordsAsync = ref.watch(debtListProvider);
  final paymentsAsync = ref.watch(debtPaymentListProvider);

  if (recordsAsync.hasError) {
    return AsyncValue.error(
      recordsAsync.error!,
      recordsAsync.stackTrace ?? StackTrace.current,
    );
  }
  if (paymentsAsync.hasError) {
    return AsyncValue.error(
      paymentsAsync.error!,
      paymentsAsync.stackTrace ?? StackTrace.current,
    );
  }
  if (!recordsAsync.hasValue || !paymentsAsync.hasValue) {
    return const AsyncValue.loading();
  }

  return AsyncValue.data(
    summarizeDebts(
      recordsAsync.requireValue,
      buildPaidTotals(paymentsAsync.requireValue),
    ),
  );
});
