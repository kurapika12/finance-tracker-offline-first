import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/database/isar_provider.dart';
import '../../domain/debt_payment_repository.dart';
import 'debt_payment_repository_impl.dart';

final debtPaymentRepositoryProvider = FutureProvider<DebtPaymentRepository>((
  ref,
) async {
  final isar = await ref.watch(isarProvider.future);
  return DebtPaymentRepositoryImpl(isar);
});
