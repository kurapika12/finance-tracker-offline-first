import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/debt_payment_model.dart';
import '../../data/repositories/debt_payment_repository_provider.dart';

class DebtPaymentListNotifier extends AsyncNotifier<List<DebtPayment>> {
  @override
  Future<List<DebtPayment>> build() async {
    final repo = await ref.watch(debtPaymentRepositoryProvider.future);
    return repo.getAllPayments();
  }

  Future<void> add(DebtPayment payment) async {
    final repo = await ref.read(debtPaymentRepositoryProvider.future);
    await repo.addPayment(payment);
    ref.invalidateSelf();
    await future;
  }

  Future<void> updatePayment(DebtPayment payment) async {
    final repo = await ref.read(debtPaymentRepositoryProvider.future);
    await repo.updatePayment(payment);
    ref.invalidateSelf();
    await future;
  }

  Future<void> deletePayment(String uuid) async {
    final repo = await ref.read(debtPaymentRepositoryProvider.future);
    await repo.deletePayment(uuid);
    ref.invalidateSelf();
    await future;
  }
}

final debtPaymentListProvider =
    AsyncNotifierProvider<DebtPaymentListNotifier, List<DebtPayment>>(
      DebtPaymentListNotifier.new,
    );
