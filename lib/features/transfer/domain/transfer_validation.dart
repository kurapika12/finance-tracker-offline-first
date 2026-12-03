import 'package:finance_tracker/features/wallet/data/models/wallet_model.dart';

/// Hasil pemeriksaan sebuah transfer.
class TransferValidationResult {
  const TransferValidationResult._(this.error, this.fromWallet, this.toWallet);

  /// Pesan kesalahan; `null` berarti valid.
  final String? error;

  final WalletModel? fromWallet;
  final WalletModel? toWallet;

  bool get isValid => error == null;
}

/// Validasi transfer antar-dompet (murni, tanpa Isar/Flutter).
///
/// `availableWallets` = dompet aktif; saat mengedit transfer, dompet arsip
/// yang menaungi transfer tersebut ikut disertakan agar edit tetap mungkin.
///
/// Kebijakan saldo: aplikasi tidak pernah memblokir transaksi karena saldo
/// kurang (lihat `docs/DECISIONS.md` ADR-007), sehingga transfer juga tidak
/// memblokir — saldo negatif hanya ditampilkan berwarna merah di UI.
TransferValidationResult validateTransfer({
  required List<WalletModel> availableWallets,
  String? fromWalletUuid,
  String? toWalletUuid,
  double? amount,
}) {
  if (fromWalletUuid == null || fromWalletUuid.isEmpty) {
    return const TransferValidationResult._('Pilih dompet asal', null, null);
  }
  if (toWalletUuid == null || toWalletUuid.isEmpty) {
    return const TransferValidationResult._('Pilih dompet tujuan', null, null);
  }
  if (fromWalletUuid == toWalletUuid) {
    return const TransferValidationResult._(
      'Dompet asal dan tujuan tidak boleh sama',
      null,
      null,
    );
  }
  if (amount == null || amount <= 0) {
    return const TransferValidationResult._(
      'Nominal harus lebih besar dari nol',
      null,
      null,
    );
  }

  WalletModel? from;
  WalletModel? to;
  for (final wallet in availableWallets) {
    if (wallet.uuid == fromWalletUuid) from = wallet;
    if (wallet.uuid == toWalletUuid) to = wallet;
  }
  if (from == null || to == null) {
    return const TransferValidationResult._(
      'Dompet tidak ditemukan atau sudah diarsipkan',
      null,
      null,
    );
  }

  return TransferValidationResult._(null, from, to);
}

/// Nominal yang sudah dibersihkan dari format ribuan ('Rp1.000.000' /
/// '1.000.000' → 1000000). Mengembalikan null bila kosong/tidak valid.
double? parseTransferAmount(String raw) {
  final digitsOnly = raw.replaceAll('.', '').trim();
  if (digitsOnly.isEmpty) return null;
  final parsed = double.tryParse(digitsOnly);
  if (parsed == null || parsed <= 0) return null;
  return parsed;
}
