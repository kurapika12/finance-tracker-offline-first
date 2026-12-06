import 'package:finance_tracker/features/wallet/data/models/wallet_model.dart';

import '../data/models/debt_payment_model.dart';
import '../data/models/debt_record_model.dart';

/// Kecualikan pemakaian lintas fitur yang tidak valid.
///
/// Dilempar repository saat aturan bisnis dilanggar (mis. nominal melebihi
/// sisa). Pesan ditampilkan apa adanya ke pengguna.
class DebtPaymentException implements Exception {
  const DebtPaymentException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Hasil pemeriksaan sebuah pembayaran utang/piutang.
class DebtPaymentValidationResult {
  const DebtPaymentValidationResult._(this.error, this.wallet);

  /// Pesan kesalahan; `null` berarti valid.
  final String? error;

  /// Dompet terpilih (hanya untuk mode `linkedWallet`).
  final WalletModel? wallet;

  bool get isValid => error == null;
}

/// Validasi pembayaran (murni, tanpa Isar/Flutter).
///
/// Aturan (M4): nominal > 0; total pembayaran tidak boleh melebihi nominal
/// awal; catatan lunas maupun terarsip tidak menerima pembayaran; mode
/// `linkedWallet` wajib memilih dompet aktif; mode `unlinkedWallet` wajib
/// menyimpan `walletUuid = null`.
///
/// - `otherPaymentsTotal` = Σ pembayaran catatan tersebut **kecuali** yang
///   sedang diedit — agar edit tidak ikut terhitung dua kali.
/// - `availableWallets` berisi dompet **aktif**; saat mengedit, dompet arsip
///   yang menaungi pembayaran ikut disertakan (pola sama dengan form
///   catatan & transfer).
DebtPaymentValidationResult validateDebtPayment({
  required List<WalletModel> availableWallets,
  required DebtPaymentMode mode,
  required double initialAmount,
  required double otherPaymentsTotal,
  required bool recordArchived,
  double? amount,
  String? walletUuid,
}) {
  if (recordArchived) {
    return const DebtPaymentValidationResult._(
      'Catatan sudah diarsipkan dan tidak menerima pembayaran baru',
      null,
    );
  }
  if (amount == null) {
    return const DebtPaymentValidationResult._(
      'Nominal pembayaran wajib diisi',
      null,
    );
  }
  if (amount <= 0) {
    return const DebtPaymentValidationResult._(
      'Nominal pembayaran harus lebih besar dari nol',
      null,
    );
  }
  if (otherPaymentsTotal >= initialAmount) {
    return const DebtPaymentValidationResult._('Catatan sudah lunas', null);
  }
  if (otherPaymentsTotal + amount > initialAmount) {
    return const DebtPaymentValidationResult._(
      'Pembayaran melebihi sisa nominal catatan',
      null,
    );
  }
  if (mode == DebtPaymentMode.unlinkedWallet) {
    if (walletUuid != null && walletUuid.isNotEmpty) {
      return const DebtPaymentValidationResult._(
        'Mode tanpa dompet tidak boleh menyimpan dompet',
        null,
      );
    }
    return const DebtPaymentValidationResult._(null, null);
  }

  if (walletUuid == null || walletUuid.isEmpty) {
    return const DebtPaymentValidationResult._(
      'Pilih dompet untuk pembayaran terhubung',
      null,
    );
  }
  for (final wallet in availableWallets) {
    if (wallet.uuid == walletUuid) {
      return DebtPaymentValidationResult._(null, wallet);
    }
  }
  return const DebtPaymentValidationResult._(
    'Dompet tidak ditemukan atau sudah diarsipkan',
    null,
  );
}

/// Label pemilih dompet pembayaran — **berbeda** dari label catatan awal
/// (`walletLabelFor`): utang dibayar **dari** dompet sumber; piutang
/// diterima **ke** dompet tujuan penerimaan.
String paymentWalletLabelFor(DebtType type) {
  return type == DebtType.debt ? 'Dompet sumber' : 'Dompet tujuan penerimaan';
}
