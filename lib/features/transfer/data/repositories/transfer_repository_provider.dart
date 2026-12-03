import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/database/isar_provider.dart';
import '../../domain/transfer_repository.dart';
import 'transfer_repository_impl.dart';

final transferRepositoryProvider = FutureProvider<TransferRepository>((
  ref,
) async {
  final isar = await ref.watch(isarProvider.future);
  return TransferRepositoryImpl(isar);
});
