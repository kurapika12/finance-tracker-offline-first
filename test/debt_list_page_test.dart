import 'dart:async';

import 'package:finance_tracker/features/debt/data/models/debt_payment_model.dart';
import 'package:finance_tracker/features/debt/data/models/debt_record_model.dart';
import 'package:finance_tracker/features/debt/data/repositories/debt_payment_repository_provider.dart';
import 'package:finance_tracker/features/debt/data/repositories/debt_record_repository_provider.dart';
import 'package:finance_tracker/features/debt/domain/debt_payment_repository.dart';
import 'package:finance_tracker/features/debt/domain/debt_repository.dart';
import 'package:finance_tracker/features/debt/presentation/pages/debt_list_page.dart';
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

class _FakeDebtRepository implements DebtRepository {
  _FakeDebtRepository({List<DebtRecord>? seed, this.fail = false})
    : items = [...?seed];

  final List<DebtRecord> items;
  bool fail;
  Completer<void>? gate;

  @override
  Future<List<DebtRecord>> getAllDebts() async {
    final waiting = gate;
    if (waiting != null) await waiting.future;
    if (fail) throw Exception('database rusak');
    return items;
  }

  @override
  Future<void> addDebt(DebtRecord record) async {
    items.insert(0, record);
  }

  @override
  Future<void> updateDebt(DebtRecord record) async {}

  @override
  Future<void> setArchived(String uuid, {required bool archived}) async {
    for (final item in items) {
      if (item.uuid == uuid) item.isArchived = archived;
    }
  }

  @override
  Future<DebtRecord?> getByUuid(String uuid) async {
    for (final item in items) {
      if (item.uuid == uuid) return item;
    }
    return null;
  }
}

class _FakeDebtPaymentRepository implements DebtPaymentRepository {
  _FakeDebtPaymentRepository({List<DebtPayment>? seed}) : items = [...?seed];

  final List<DebtPayment> items;

  @override
  Future<void> addPayment(DebtPayment payment) async {
    items.insert(0, payment);
  }

  @override
  Future<void> updatePayment(DebtPayment payment) async {}

  @override
  Future<void> deletePayment(String uuid) async {
    items.removeWhere((p) => p.uuid == uuid);
  }

  @override
  Future<List<DebtPayment>> getAllPayments() async => items;

  @override
  Future<List<DebtPayment>> getPaymentsForRecord(String debtRecordUuid) async {
    return items
        .where((p) => p.debtRecordUuid == debtRecordUuid)
        .toList(growable: false);
  }

  @override
  Future<DebtPayment?> getByUuid(String uuid) async {
    for (final payment in items) {
      if (payment.uuid == uuid) return payment;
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

DebtRecord _debt({
  required String uuid,
  required DebtType type,
  required String personName,
  required double initialAmount,
  DebtRecordMode mode = DebtRecordMode.unlinkedWallet,
  String? walletUuid,
  bool isArchived = false,
}) {
  final now = DateTime(2026, 1, 15);
  return DebtRecord()
    ..uuid = uuid
    ..type = type
    ..personName = personName
    ..initialAmount = initialAmount
    ..borrowedAt = now
    ..mode = mode
    ..walletUuid = walletUuid
    ..isArchived = isArchived
    ..createdAt = now
    ..updatedAt = now;
}

Future<void> _pump(
  WidgetTester tester,
  List<WalletModel> wallets,
  _FakeDebtRepository debts, [
  List<DebtPayment> seedPayments = const [],
]) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        walletRepositoryProvider.overrideWith((ref) async {
          return _FakeWalletRepository(wallets);
        }),
        debtRepositoryProvider.overrideWith((ref) async => debts),
        debtPaymentRepositoryProvider.overrideWith(
          (ref) async => _FakeDebtPaymentRepository(seed: seedPayments),
        ),
      ],
      child: const MaterialApp(home: DebtListPage()),
    ),
  );
}

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('loading state ditampilkan saat data belum siap', (tester) async {
    final debts = _FakeDebtRepository()..gate = Completer<void>();
    await _pump(tester, [_wallet('a', 'BSI', isDefault: true)], debts);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    debts.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('empty state tab Utang bila belum ada catatan', (tester) async {
    await _pump(tester, [
      _wallet('a', 'BSI', isDefault: true),
    ], _FakeDebtRepository());
    await tester.pumpAndSettle();

    expect(find.text('Belum ada utang'), findsOneWidget);
    expect(find.text('Catat utang'), findsOneWidget);
  });

  testWidgets('tab Piutang menampilkan empty state khusus piutang', (
    tester,
  ) async {
    await _pump(tester, [
      _wallet('a', 'BSI', isDefault: true),
    ], _FakeDebtRepository());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Piutang'));
    await tester.pumpAndSettle();

    expect(find.text('Belum ada piutang'), findsOneWidget);
    expect(find.text('Catat piutang'), findsOneWidget);
  });

  testWidgets('daftar menampilkan nama orang, status, dan sisa nominal', (
    tester,
  ) async {
    final debts = _FakeDebtRepository(
      seed: [
        _debt(
          uuid: 'd1',
          type: DebtType.debt,
          personName: 'Budi',
          initialAmount: 100000,
        ),
        _debt(
          uuid: 'r1',
          type: DebtType.receivable,
          personName: 'Sari',
          initialAmount: 50000,
          mode: DebtRecordMode.linkedWallet,
          walletUuid: 'a',
        ),
      ],
    );
    await _pump(tester, [
      _wallet('a', 'BSI', isDefault: true),
      _wallet('b', 'DANA'),
    ], debts);
    await tester.pumpAndSettle();

    // Tab Utang: catatan Budi + ringkasan sisa.
    expect(find.text('Budi'), findsOneWidget);
    expect(find.text('Belum Dibayar'), findsOneWidget);
    expect(find.textContaining('Rp100.000'), findsWidgets);
    expect(find.textContaining('Tanpa dompet'), findsOneWidget);
    expect(
      find.text('2'),
      findsOneWidget,
      reason: 'jumlah catatan aktif (1 utang + 1 piutang)',
    );

    // Tab Piutang: catatan Sari dengan dompet sumber.
    await tester.tap(find.text('Piutang'));
    await tester.pumpAndSettle();

    expect(find.text('Sari'), findsOneWidget);
    expect(find.textContaining('BSI'), findsWidgets);
    expect(find.textContaining('Rp50.000'), findsWidgets);
  });

  testWidgets('arsip menyembunyikan catatan aktif dan menampilkan arsip', (
    tester,
  ) async {
    final debts = _FakeDebtRepository(
      seed: [
        _debt(
          uuid: 'd1',
          type: DebtType.debt,
          personName: 'Aktif',
          initialAmount: 10000,
        ),
        _debt(
          uuid: 'd2',
          type: DebtType.debt,
          personName: 'Arsipkan',
          initialAmount: 20000,
          isArchived: true,
        ),
      ],
    );
    await _pump(tester, [_wallet('a', 'BSI', isDefault: true)], debts);
    await tester.pumpAndSettle();

    expect(find.text('Aktif'), findsOneWidget);
    expect(find.text('Arsipkan'), findsNothing);

    await tester.tap(find.byIcon(Icons.inventory_2_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Aktif'), findsNothing);
    expect(find.text('Arsipkan'), findsOneWidget);
  });

  testWidgets('error state ditampilkan bila pemuatan gagal', (tester) async {
    final debts = _FakeDebtRepository(fail: true);
    await _pump(tester, [_wallet('a', 'BSI', isDefault: true)], debts);
    await tester.pumpAndSettle();

    expect(find.text('Gagal memuat catatan'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
  });

  testWidgets('status dan sisa memakai total pembayaran', (tester) async {
    final debts = _FakeDebtRepository(
      seed: [
        _debt(
          uuid: 'd1',
          type: DebtType.debt,
          personName: 'Budi',
          initialAmount: 100000,
        ),
      ],
    );
    await _pump(
      tester,
      [_wallet('a', 'BSI', isDefault: true)],
      debts,
      [
        DebtPayment()
          ..uuid = 'p1'
          ..debtRecordUuid = 'd1'
          ..amount = 40000
          ..date = DateTime(2026, 1, 20)
          ..mode = DebtPaymentMode.unlinkedWallet
          ..createdAt = DateTime(2026, 1, 20)
          ..updatedAt = DateTime(2026, 1, 20),
      ],
    );
    await tester.pumpAndSettle();

    expect(find.text('Sebagian'), findsOneWidget);
    expect(find.textContaining('Rp60.000'), findsWidgets);
  });
}
