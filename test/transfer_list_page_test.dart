import 'dart:async';

import 'package:finance_tracker/features/transfer/data/models/transfer_model.dart';
import 'package:finance_tracker/features/transfer/data/repositories/transfer_repository_provider.dart';
import 'package:finance_tracker/features/transfer/domain/transfer_repository.dart';
import 'package:finance_tracker/features/transfer/presentation/pages/transfer_list_page.dart';
import 'package:finance_tracker/features/wallet/data/models/wallet_model.dart';
import 'package:finance_tracker/features/wallet/data/repositories/wallet_repository_provider.dart';
import 'package:finance_tracker/features/wallet/domain/wallet_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeWalletRepository implements WalletRepository {
  _FakeWalletRepository(this.wallets);

  final List<WalletModel> wallets;

  @override
  Future<List<WalletModel>> getWallets({bool includeArchived = false}) async {
    return includeArchived
        ? wallets
        : wallets.where((w) => !w.isArchived).toList();
  }

  @override
  Future<WalletModel?> getByUuid(String uuid) async {
    for (final wallet in wallets) {
      if (wallet.uuid == uuid) return wallet;
    }
    return null;
  }

  @override
  Future<WalletModel?> getDefaultWallet() async {
    for (final wallet in wallets) {
      if (wallet.isDefault && !wallet.isArchived) return wallet;
    }
    return null;
  }

  @override
  Future<void> addWallet(WalletModel wallet) async => wallets.add(wallet);

  @override
  Future<void> updateWallet(WalletModel wallet) async {}

  @override
  Future<void> archiveWallet(String uuid) async {}

  @override
  Future<void> unarchiveWallet(String uuid) async {}

  @override
  Future<void> setDefaultWallet(String uuid) async {}
}

class _FakeTransferRepository implements TransferRepository {
  _FakeTransferRepository({List<TransferModel>? seed, this.fail = false})
    : items = [...?seed];

  final List<TransferModel> items;
  bool fail;
  Completer<void>? gate;

  @override
  Future<List<TransferModel>> getAllTransfers() async {
    final waiting = gate;
    if (waiting != null) await waiting.future;
    if (fail) throw Exception('database rusak');
    return items;
  }

  @override
  Future<void> addTransfer(TransferModel transfer) async {
    items.insert(0, transfer);
  }

  @override
  Future<void> updateTransfer(TransferModel transfer) async {}

  @override
  Future<void> deleteTransfer(String uuid) async {
    items.removeWhere((t) => t.uuid == uuid);
  }

  @override
  Future<TransferModel?> getByUuid(String uuid) async {
    for (final transfer in items) {
      if (transfer.uuid == uuid) return transfer;
    }
    return null;
  }
}

WalletModel _wallet(String uuid, String name, {bool isDefault = false}) {
  final now = DateTime(2026, 1, 1);
  return WalletModel()
    ..uuid = uuid
    ..name = name
    ..type = WalletType.bank
    ..initialBalance = 0
    ..isDefault = isDefault
    ..createdAt = now
    ..updatedAt = now;
}

TransferModel _transfer({
  required String uuid,
  required String from,
  required String to,
  required double amount,
}) {
  final now = DateTime(2026, 1, 12);
  return TransferModel()
    ..uuid = uuid
    ..fromWalletUuid = from
    ..toWalletUuid = to
    ..amount = amount
    ..date = now
    ..createdAt = now
    ..updatedAt = now;
}

Future<void> _pump(
  WidgetTester tester,
  List<WalletModel> wallets,
  _FakeTransferRepository transfers,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        walletRepositoryProvider.overrideWith((ref) async {
          return _FakeWalletRepository(wallets);
        }),
        transferRepositoryProvider.overrideWith((ref) async => transfers),
      ],
      child: const MaterialApp(home: TransferListPage()),
    ),
  );
}

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('loading state ditampilkan saat data belum siap', (tester) async {
    final transfers = _FakeTransferRepository()..gate = Completer<void>();
    await _pump(tester, [_wallet('a', 'BSI', isDefault: true)], transfers);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    transfers.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('empty state bila dompet aktif kurang dari dua', (tester) async {
    await _pump(tester, [
      _wallet('a', 'BSI', isDefault: true),
    ], _FakeTransferRepository());
    await tester.pumpAndSettle();

    expect(find.text('Butuh minimal 2 dompet'), findsOneWidget);
    expect(find.text('Buat dompet'), findsOneWidget);
  });

  testWidgets('empty state "belum ada transfer" bila dompet cukup', (
    tester,
  ) async {
    await _pump(tester, [
      _wallet('a', 'BSI', isDefault: true),
      _wallet('b', 'DANA'),
    ], _FakeTransferRepository());
    await tester.pumpAndSettle();

    expect(find.text('Belum ada transfer'), findsOneWidget);
    expect(find.text('Buat transfer'), findsOneWidget);
  });

  testWidgets('riwayat transfer menampilkan asal, tujuan, dan nominal', (
    tester,
  ) async {
    final transfers = _FakeTransferRepository(
      seed: [_transfer(uuid: 'tr1', from: 'a', to: 'b', amount: 100000)],
    );
    await _pump(tester, [
      _wallet('a', 'BSI', isDefault: true),
      _wallet('b', 'DANA'),
    ], transfers);
    await tester.pumpAndSettle();

    expect(find.text('BSI → DANA'), findsOneWidget);
    expect(find.textContaining('Rp100.000'), findsWidgets);
    expect(find.byIcon(Icons.swap_horiz_rounded), findsWidgets);
  });

  testWidgets('error state ditampilkan bila pemuatan gagal', (tester) async {
    final transfers = _FakeTransferRepository(fail: true);
    await _pump(tester, [
      _wallet('a', 'BSI', isDefault: true),
      _wallet('b', 'DANA'),
    ], transfers);
    await tester.pumpAndSettle();

    expect(find.text('Gagal memuat transfer'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
  });
}
