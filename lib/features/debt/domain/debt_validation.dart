import 'package:finance_tracker/features/wallet/data/models/wallet_model.dart';

import '../data/models/debt_record_model.dart';

/// Hasil pemeriksaan sebuah catatan utang/piutang.
class DebtValidationResult {
  const DebtValidationResult._(this.error, this.wallet);

  /// Pesan kesalahan; `null` berarti valid.
  final String? error;

  /// Dompet terpilih (hanya untuk mode `linkedWallet`).
  final WalletModel? wallet;

  bool get isValid => error == null;
}

/// Validasi catatan utang/piutang (murni, tanpa Isar/Flutter).
///
/// Aturan: nama orang wajib, nominal > 0, dan mode `linkedWallet` wajib
/// memilih dompet. `availableWallets` berisi dompet **aktif**; saat mengedit,
/// dompet arsip yang menaungi catatan ikut disertakan agar catatan lama
/// tetap bisa disimpan ulang (pola sama dengan form transfer).
DebtValidationResult validateDebtRecord({
  required List<WalletModel> availableWallets,
  required DebtRecordMode mode,
  String? personName,
  double? amount,
  String? walletUuid,
}) {
  if (personName == null || personName.trim().isEmpty) {
    return const DebtValidationResult._('Nama orang wajib diisi', null);
  }
  if (amount == null || amount <= 0) {
    return const DebtValidationResult._(
      'Nominal harus lebih besar dari nol',
      null,
    );
  }
  if (mode == DebtRecordMode.unlinkedWallet) {
    return const DebtValidationResult._(null, null);
  }

  if (walletUuid == null || walletUuid.isEmpty) {
    return const DebtValidationResult._('Pilih dompet', null);
  }
  for (final wallet in availableWallets) {
    if (wallet.uuid == walletUuid) {
      return DebtValidationResult._(null, wallet);
    }
  }
  return const DebtValidationResult._(
    'Dompet tidak ditemukan atau sudah diarsipkan',
    null,
  );
}

/// Label pilihan dompet sesuai jenis catatan.
String walletLabelFor(DebtType type) {
  return type == DebtType.debt ? 'Dompet penerima' : 'Dompet sumber';
}

/// Nominal yang sudah dibersihkan dari format ribuan ('Rp1.000.000' /
/// '1.000.000' → 1000000). Mengembalikan null bila kosong/tidak valid.
double? parseDebtAmount(String raw) {
  final digitsOnly = raw.replaceAll('.', '').trim();
  if (digitsOnly.isEmpty) return null;
  final parsed = double.tryParse(digitsOnly);
  if (parsed == null || parsed <= 0) return null;
  return parsed;
}
