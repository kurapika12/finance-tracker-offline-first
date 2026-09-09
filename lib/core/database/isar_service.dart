import 'package:isar_community/isar.dart';
import 'package:path_provider/path_provider.dart';
import 'package:finance_tracker/features/transaction/data/models/transaction_model.dart';

Future<Isar> openIsar() async {
  final dir = await getApplicationDocumentsDirectory();
  return Isar.open([TransactionModelSchema], directory: dir.path);
}
