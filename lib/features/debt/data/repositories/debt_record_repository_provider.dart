import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/database/isar_provider.dart';
import '../../domain/debt_repository.dart';
import 'debt_record_repository_impl.dart';

final debtRepositoryProvider = FutureProvider<DebtRepository>((ref) async {
  final isar = await ref.watch(isarProvider.future);
  return DebtRecordRepositoryImpl(isar);
});
