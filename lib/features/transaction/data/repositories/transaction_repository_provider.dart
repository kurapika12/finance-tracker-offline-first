import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/database/isar_provider.dart';
import '../../domain/transaction_repository.dart';
import 'transaction_repository_impl.dart';

final transactionRepositoryProvider = FutureProvider<TransactionRepository>((
  ref,
) async {
  final isar = await ref.watch(isarProvider.future);
  return TransactionRepositoryImpl(isar);
});
