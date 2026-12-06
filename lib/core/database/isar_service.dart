import 'package:isar_community/isar.dart';
import 'package:path_provider/path_provider.dart';
import 'package:finance_tracker/features/debt/data/models/debt_record_model.dart';
import 'package:finance_tracker/features/debt/data/models/debt_payment_model.dart';
import 'package:finance_tracker/features/transaction/data/models/transaction_model.dart';
import 'package:finance_tracker/features/transfer/data/models/transfer_model.dart';
import 'package:finance_tracker/features/wallet/data/models/wallet_model.dart';
import 'package:finance_tracker/features/wallet/data/services/wallet_migration.dart';

Future<Isar> openIsar() async {
  final dir = await getApplicationDocumentsDirectory();
  final isar = await Isar.open([
    TransactionModelSchema,
    WalletModelSchema,
    TransferModelSchema,
    DebtRecordSchema,
    DebtPaymentSchema,
  ], directory: dir.path);
  // Isar menangani perubahan schema aditif secara otomatis. Migrasi data
  // (menghubungkan transaksi lama ke dompet default) dijalankan setelahnya.
  await WalletMigration.run(isar);
  return isar;
}
