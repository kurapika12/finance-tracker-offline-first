import 'package:finance_tracker/features/debt/data/models/debt_payment_model.dart';
import 'package:finance_tracker/features/debt/data/models/debt_record_model.dart';
import 'package:finance_tracker/features/debt/data/repositories/debt_payment_repository_provider.dart';
import 'package:finance_tracker/features/debt/data/repositories/debt_record_repository_provider.dart';
import 'package:finance_tracker/features/debt/domain/debt_payment_repository.dart';
import 'package:finance_tracker/features/debt/domain/debt_repository.dart';
import 'package:finance_tracker/features/debt/presentation/pages/debt_detail_page.dart';
import 'package:finance_tracker/features/debt/presentation/pages/debt_payment_form_page.dart';
import 'package:finance_tracker/features/wallet/data/models/wallet_model.dart';
import 'package:finance_tracker/features/wallet/data/repositories/wallet_repository_provider.dart';
import 'package:finance_tracker/features/wallet/domain/wallet_balance.dart';
import 'package:finance_tracker/features/wallet/domain/wallet_repository.dart';
import 'package:finance_tracker/features/wallet/presentation/providers/wallet_balances_provider.dart';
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
  _FakeDebtRepository({List<DebtRecord>? seed}) : items = [...?seed];

  final List<DebtRecord> items;

  @override
  Future<List<DebtRecord>> getAllDebts() async => items;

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
  Future<void> updatePayment(DebtPayment payment) async {
    final index = items.indexWhere((p) => p.uuid == payment.uuid);
    if (index >= 0) items[index] = payment;
  }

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

DebtRecord _record({
  String uuid = 'd1',
  DebtType type = DebtType.debt,
  double initialAmount = 100000,
  DebtRecordMode mode = DebtRecordMode.unlinkedWallet,
  String? walletUuid,
  bool isArchived = false,
}) {
  final now = DateTime(2026, 1, 15);
  return DebtRecord()
    ..uuid = uuid
    ..type = type
    ..personName = 'Budi'
    ..initialAmount = initialAmount
    ..borrowedAt = now
    ..mode = mode
    ..walletUuid = walletUuid
    ..isArchived = isArchived
    ..createdAt = now
    ..updatedAt = now;
}

DebtPayment _payment({
  String uuid = 'p1',
  required String recordUuid,
  required double amount,
  DebtPaymentMode mode = DebtPaymentMode.unlinkedWallet,
  String? walletUuid,
}) {
  final now = DateTime(2026, 1, 20);
  return DebtPayment()
    ..uuid = uuid
    ..debtRecordUuid = recordUuid
    ..amount = amount
    ..date = now
    ..mode = mode
    ..walletUuid = walletUuid
    ..createdAt = now
    ..updatedAt = now;
}

WalletModel _wallet(String uuid, String name) {
  final now = DateTime(2026, 1, 1);
  return WalletModel()
    ..uuid = uuid
    ..name = name
    ..type = WalletType.cash
    ..initialBalance = 0
    ..createdAt = now
    ..updatedAt = now;
}

Future<void> _pumpDetail(
  WidgetTester tester, {
  required DebtRecord record,
  List<DebtPayment> payments = const [],
  List<WalletModel> wallets = const [],
}) async {
  // Viewport tinggi agar seluruh isi ListView (riwayat & aksi) terbangun.
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        debtRepositoryProvider.overrideWith(
          (ref) async => _FakeDebtRepository(seed: [record]),
        ),
        debtPaymentRepositoryProvider.overrideWith(
          (ref) async => _FakeDebtPaymentRepository(seed: payments),
        ),
        walletRepositoryProvider.overrideWith(
          (ref) async => _FakeWalletRepository(wallets),
        ),
      ],
      child: MaterialApp(home: DebtDetailPage(record: record)),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpForm(
  WidgetTester tester, {
  required DebtRecord record,
  List<DebtPayment> payments = const [],
  List<WalletModel> wallets = const [],
}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        walletRepositoryProvider.overrideWith(
          (ref) async => _FakeWalletRepository(wallets),
        ),
        walletBalancesProvider.overrideWith(
          (ref) => AsyncValue.data([
            for (final wallet in wallets)
              WalletBalance(wallet: wallet, income: 0, expense: 0),
          ]),
        ),
        debtPaymentRepositoryProvider.overrideWith(
          (ref) async => _FakeDebtPaymentRepository(seed: payments),
        ),
      ],
      child: MaterialApp(home: DebtPaymentFormPage(record: record)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('halaman detail — riwayat pembayaran', () {
    testWidgets('menampilkan sudah dibayar, sisa, dan status dari riwayat', (
      tester,
    ) async {
      await _pumpDetail(
        tester,
        record: _record(initialAmount: 100000),
        payments: [_payment(recordUuid: 'd1', amount: 40000)],
      );

      expect(
        find.text('Rp40.000'),
        findsWidgets,
        reason: 'sudah dibayar (baris info & tile riwayat)',
      );
      expect(
        find.text('Rp60.000'),
        findsWidgets,
        reason: 'sisa tampil di header & baris info',
      );
      expect(find.text('Sebagian'), findsWidgets);
      expect(find.text('Rp100.000'), findsWidgets, reason: 'nominal awal');
    });

    testWidgets('empty state bila belum ada pembayaran', (tester) async {
      await _pumpDetail(tester, record: _record(initialAmount: 75000));

      expect(find.textContaining('Belum ada pembayaran'), findsOneWidget);
      expect(find.text('Belum Dibayar'), findsWidgets);
      expect(find.text('Catat pembayaran'), findsOneWidget);
    });

    testWidgets('pembayaran tampil per baris dengan dompet & tanggal', (
      tester,
    ) async {
      await _pumpDetail(
        tester,
        record: _record(
          initialAmount: 100000,
          mode: DebtRecordMode.linkedWallet,
          walletUuid: 'a',
        ),
        payments: [
          _payment(
            uuid: 'p1',
            recordUuid: 'd1',
            amount: 30000,
            mode: DebtPaymentMode.unlinkedWallet,
          ),
          _payment(
            uuid: 'p2',
            recordUuid: 'd1',
            amount: 20000,
            mode: DebtPaymentMode.linkedWallet,
            walletUuid: 'a',
          ),
        ],
        wallets: [_wallet('a', 'Tunai')],
      );

      expect(find.text('Rp30.000'), findsOneWidget);
      expect(find.text('Rp20.000'), findsOneWidget);
      expect(find.textContaining('Tanpa dompet'), findsOneWidget);
      expect(find.textContaining('Tunai'), findsWidgets);
      expect(find.text('2x'), findsOneWidget, reason: 'jumlah pembayaran');
      // Catatan terhubung + ada pembayaran tanpa dompet → info tampil.
      expect(
        find.textContaining('saldo dompet tidak mencerminkan'),
        findsOneWidget,
      );
    });

    testWidgets('tombol catat pembayaran hilang setelah lunas', (tester) async {
      await _pumpDetail(
        tester,
        record: _record(initialAmount: 50000),
        payments: [_payment(recordUuid: 'd1', amount: 50000)],
      );

      expect(find.text('Catat pembayaran'), findsNothing);
      expect(find.text('Seluruh nominal sudah dibayar'), findsOneWidget);
      expect(find.text('Lunas'), findsWidgets);
    });

    testWidgets('edit catatan dinonaktifkan saat sudah ada pembayaran', (
      tester,
    ) async {
      await _pumpDetail(
        tester,
        record: _record(initialAmount: 100000),
        payments: [_payment(recordUuid: 'd1', amount: 10000)],
      );

      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Edit catatan'),
      );
      expect(button.onPressed, isNull);
      expect(
        find.text('Catatan sudah memiliki pembayaran dan tidak bisa diedit.'),
        findsOneWidget,
      );
    });

    testWidgets('edit catatan aktif bila belum ada pembayaran', (tester) async {
      await _pumpDetail(tester, record: _record(initialAmount: 100000));

      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Edit catatan'),
      );
      expect(button.onPressed, isNotNull);
      expect(
        find.text('Catatan sudah memiliki pembayaran dan tidak bisa diedit.'),
        findsNothing,
      );
    });

    testWidgets('catatan arsip tidak menawarkan aksi pembayaran', (
      tester,
    ) async {
      await _pumpDetail(
        tester,
        record: _record(initialAmount: 100000, isArchived: true),
        payments: [_payment(recordUuid: 'd1', amount: 20000)],
      );

      expect(find.text('Catat pembayaran'), findsNothing);
      expect(find.text('Aktifkan kembali'), findsOneWidget);
      // Riwayat tetap terlihat (read-only) — baris info & tile riwayat.
      expect(find.text('Rp20.000'), findsWidgets);
    });
  });

  group('form pembayaran', () {
    testWidgets('menampilkan sisa nominal yang tersedia sebelum pembayaran', (
      tester,
    ) async {
      await _pumpForm(
        tester,
        record: _record(initialAmount: 100000),
        payments: [_payment(recordUuid: 'd1', amount: 60000)],
        wallets: [_wallet('a', 'Tunai')],
      );

      expect(
        find.textContaining(
          'Nominal awal Rp100.000 · sisa sebelum pembayaran ini Rp40.000',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('sisa Rp40.000'), findsOneWidget);
    });

    testWidgets('info tampil saat mode pembayaran beda dari catatan awal', (
      tester,
    ) async {
      await _pumpForm(
        tester,
        record: _record(
          initialAmount: 100000,
          mode: DebtRecordMode.unlinkedWallet,
        ),
        wallets: [_wallet('a', 'Tunai')],
      );

      // Default mode mengikuti catatan (tanpa dompet) → belum ada info.
      expect(find.textContaining('Catatan awal tanpa dompet'), findsNothing);

      await tester.tap(find.text('Terhubung dompet'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Catatan awal tanpa dompet'), findsOneWidget);
      // Label picker di-uppercase oleh DebtFieldLabel.
      expect(find.text('DOMPET SUMBER'), findsOneWidget);
    });

    testWidgets('pembayaran melebihi sisa nominal ditolak dengan pesan', (
      tester,
    ) async {
      await _pumpForm(
        tester,
        record: _record(initialAmount: 100000),
        payments: [_payment(recordUuid: 'd1', amount: 60000)],
        wallets: [_wallet('a', 'Tunai')],
      );

      await tester.enterText(find.byType(TextFormField).first, '50000');
      await tester.ensureVisible(find.text('Simpan Pembayaran'));
      await tester.tap(find.text('Simpan Pembayaran'));
      await tester.pumpAndSettle();

      expect(
        find.text('Pembayaran melebihi sisa nominal catatan'),
        findsOneWidget,
      );
    });

    testWidgets('pembayaran valid tersimpan dan menutup form', (tester) async {
      await _pumpForm(
        tester,
        record: _record(initialAmount: 100000),
        payments: [_payment(recordUuid: 'd1', amount: 60000)],
        wallets: [_wallet('a', 'Tunai')],
      );

      await tester.enterText(find.byType(TextFormField).first, '40000');
      await tester.ensureVisible(find.text('Simpan Pembayaran'));
      await tester.tap(find.text('Simpan Pembayaran'));
      await tester.pumpAndSettle();

      expect(find.byType(DebtPaymentFormPage), findsNothing);
    });
  });
}
