import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/database/isar_provider.dart';
import '../../domain/wallet_repository.dart';
import 'wallet_repository_impl.dart';

final walletRepositoryProvider = FutureProvider<WalletRepository>((ref) async {
  final isar = await ref.watch(isarProvider.future);
  return WalletRepositoryImpl(isar);
});
