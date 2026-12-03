import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/debt_record_model.dart';
import '../../data/repositories/debt_record_repository_provider.dart';

class DebtListNotifier extends AsyncNotifier<List<DebtRecord>> {
  @override
  Future<List<DebtRecord>> build() async {
    final repo = await ref.watch(debtRepositoryProvider.future);
    return repo.getAllDebts();
  }

  Future<void> add(DebtRecord record) async {
    final repo = await ref.read(debtRepositoryProvider.future);
    await repo.addDebt(record);
    ref.invalidateSelf();
    await future;
  }

  Future<void> updateDebt(DebtRecord record) async {
    final repo = await ref.read(debtRepositoryProvider.future);
    await repo.updateDebt(record);
    ref.invalidateSelf();
    await future;
  }

  Future<void> setArchived(String uuid, {required bool archived}) async {
    final repo = await ref.read(debtRepositoryProvider.future);
    await repo.setArchived(uuid, archived: archived);
    ref.invalidateSelf();
    await future;
  }
}

final debtListProvider =
    AsyncNotifierProvider<DebtListNotifier, List<DebtRecord>>(
      DebtListNotifier.new,
    );
