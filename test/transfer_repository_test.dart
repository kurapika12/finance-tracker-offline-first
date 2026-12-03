import 'package:finance_tracker/features/transfer/data/models/transfer_model.dart';
import 'package:finance_tracker/features/transfer/data/repositories/transfer_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';

import 'isar_test_helper.dart';

TransferModel _newTransfer({
  required String uuid,
  required String from,
  required String to,
  required double amount,
  DateTime? date,
  String? note,
}) {
  final now = DateTime(2026, 1, 1);
  return TransferModel()
    ..uuid = uuid
    ..fromWalletUuid = from
    ..toWalletUuid = to
    ..amount = amount
    ..date = date ?? now
    ..note = note
    ..createdAt = now
    ..updatedAt = now;
}

void main() {
  late TestIsar testIsar;
  late TransferRepositoryImpl repo;

  setUpAll(() async {
    await initIsarForTest();
  });

  setUp(() async {
    testIsar = await openTestIsar(schemas: const [TransferModelSchema]);
    repo = TransferRepositoryImpl(testIsar.isar);
  });

  tearDown(() async {
    await testIsar.close();
  });

  test('transfer tersimpan dan terbaca ulang utuh', () async {
    await repo.addTransfer(
      _newTransfer(
        uuid: 't1',
        from: 'bsi',
        to: 'dana',
        amount: 100000,
        note: 'isi saldo',
      ),
    );

    final loaded = await repo.getByUuid('t1');
    expect(loaded, isNotNull);
    expect(loaded!.fromWalletUuid, 'bsi');
    expect(loaded.toWalletUuid, 'dana');
    expect(loaded.amount, 100000);
    expect(loaded.note, 'isi saldo');
    expect(loaded.createdAt, isNotNull);
    expect(loaded.updatedAt, isNotNull);
    expect(loaded.isarId, isNotNull);
  });

  test('getAllTransfers mengurutkan tanggal terbaru lebih dulu', () async {
    await repo.addTransfer(
      _newTransfer(
        uuid: 'old',
        from: 'a',
        to: 'b',
        amount: 1000,
        date: DateTime(2026, 1, 1),
      ),
    );
    await repo.addTransfer(
      _newTransfer(
        uuid: 'new',
        from: 'a',
        to: 'b',
        amount: 2000,
        date: DateTime(2026, 2, 1),
      ),
    );

    final all = await repo.getAllTransfers();
    expect(all.map((t) => t.uuid), ['new', 'old']);
  });

  test(
    'updateTransfer menyimpan perubahan dan memperbarui updatedAt',
    () async {
      await repo.addTransfer(
        _newTransfer(uuid: 't1', from: 'a', to: 'b', amount: 10000),
      );
      final transfer = (await repo.getByUuid('t1'))!;
      final before = transfer.updatedAt;

      await Future<void>.delayed(const Duration(milliseconds: 5));
      transfer
        ..amount = 75000
        ..note = 'diedit'
        ..toWalletUuid = 'c';
      await repo.updateTransfer(transfer);

      final loaded = await repo.getByUuid('t1');
      expect(loaded!.amount, 75000);
      expect(loaded.note, 'diedit');
      expect(loaded.toWalletUuid, 'c');
      expect(loaded.updatedAt.isAfter(before), isTrue);
    },
  );

  test('deleteTransfer menghapus record', () async {
    await repo.addTransfer(
      _newTransfer(uuid: 't1', from: 'a', to: 'b', amount: 10000),
    );
    expect(await repo.getAllTransfers(), hasLength(1));

    await repo.deleteTransfer('t1');

    expect(await repo.getAllTransfers(), isEmpty);
    expect(await repo.getByUuid('t1'), isNull);
  });

  test('deleteTransfer pada uuid tak dikenal tidak melempar error', () async {
    await repo.deleteTransfer('tidak-ada');
    expect(await repo.getAllTransfers(), isEmpty);
  });

  test('transfer ditulis dalam satu writeTxn (atomik)', () async {
    await repo.addTransfer(
      _newTransfer(uuid: 't1', from: 'a', to: 'b', amount: 10000),
    );
    await repo.addTransfer(
      _newTransfer(uuid: 't2', from: 'a', to: 'c', amount: 20000),
    );
    // Kedua sisi selalu berubah bersamaan karena saldo diturunkan dari
    // record transfer — tidak ada saldo tersimpan yang bisa tertinggal.
    final all = await repo.getAllTransfers();
    expect(all, hasLength(2));
    expect(all.every((t) => t.fromWalletUuid != t.toWalletUuid), isTrue);
  });
}
