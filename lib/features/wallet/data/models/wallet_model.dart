import 'package:isar_community/isar.dart';
part 'wallet_model.g.dart';

enum WalletType { cash, bank, eWallet, savings, other }

@collection
class WalletModel {
  Id isarId = Isar.autoIncrement;

  @Index(unique: true)
  late String uuid;

  late String name;

  @enumerated
  late WalletType type;

  /// Saldo awal dicatat terpisah dan bukan bagian dari pemasukan.
  double initialBalance = 0;

  bool isArchived = false;
  bool isDefault = false;

  late DateTime createdAt;
  late DateTime updatedAt;
}
