# Arsitektur — Multi-Wallet & Transfer

Dokumen ini menjelaskan bagaimana fitur dompet (M1) dan transfer antar-dompet
(M2) menempel ke arsitektur DuitKu yang sudah ada. Gambaran umum proyek ada di
`README.md`.

## Struktur fitur

```text
lib/features/wallet/
  data/
    models/wallet_model.dart          # @collection WalletModel (+ .g.dart)
    repositories/wallet_repository_impl.dart
    services/wallet_migration.dart    # migrasi data lama, idempotent
  domain/
    wallet_repository.dart            # kontrak (abstract, tanpa Isar)
    wallet_balance.dart               # perhitungan saldo (murni)
  presentation/
    providers/wallet_repository_provider.dart
    providers/wallet_list_provider.dart     # AsyncNotifier<List<WalletModel>>
    providers/wallet_balances_provider.dart # wallet + transaksi + transfer
    pages/wallet_list_page.dart
    pages/wallet_form_page.dart

lib/features/transfer/                # baru di M2
  data/
    models/transfer_model.dart        # @collection TransferModel (+ .g.dart)
    repositories/transfer_repository_impl.dart   # satu writeTxn per operasi
    repositories/transfer_repository_provider.dart
  domain/
    transfer_repository.dart          # kontrak (abstract, tanpa Isar)
    transfer_validation.dart          # validasi murni + parse nominal
  presentation/
    providers/transfer_list_provider.dart       # AsyncNotifier<List<TransferModel>>
    pages/transfer_form_page.dart               # tambah/edit transfer
    pages/transfer_list_page.dart               # riwayat + hapus
```

Pola yang sama dengan fitur `transaction`: `domain` murni (bisa diuji tanpa
database), `data` menyimpan detail Isar, `presentation` berisi Riverpod +
halaman.

## Model data

```text
WalletModel                      TransactionModel (M1)      TransferModel (M2)
├─ uuid   @Index unique          ├─ …properti lama (0–8)    ├─ uuid @Index unique
├─ name                          └─ walletUuid String? @Index├─ fromWalletUuid
├─ type   @enumerated                (id 9, null = lama)     ├─ toWalletUuid
├─ initialBalance  (default 0)                             ├─ amount
├─ isArchived / isDefault                                  ├─ date
└─ createdAt / updatedAt                                   ├─ String? note
                                                           └─ createdAt/updatedAt
```

- `walletUuid` sengaja **nullable dan tidak unique**: data lama tetap terbaca,
  banyak transaksi menunjuk satu dompet, `null` = penanda "belum termigrasi".
- `TransferModel` terpisah dari transaksi: tidak punya `type` maupun
  `syncStatus` — transfer tidak bisa tercampur ke laporan income/expense dan
  tidak ikut sync Sheets (di luar cakupan M2).

## Alur saldo

```text
saldo dompet = initialBalance
             + Σ income  (transaksi tipe income  dengan walletUuid == uuid)
             − Σ expense (transaksi tipe expense dengan walletUuid == uuid)
             + Σ transfer masuk (toWalletUuid == uuid)
             − Σ transfer keluar (fromWalletUuid == uuid)
```

- `domain/wallet_balance.dart` menghitung semuanya tanpa menyentuh Isar:
  `calculateWalletBalance`, `calculateWalletBalances`,
  `calculateTotalWalletBalance`.
- **Satu sumber perhitungan**: tidak ada kolom saldo tersimpan di `WalletModel`
  maupun tempat lain, sehingga edit/hapus transaksi maupun transfer otomatis
  konsisten dan transfer bersifat atomik (lihat ADR-008/009).
- **`initialBalance` tidak pernah dihitung sebagai pemasukan**, dan transfer
  tidak pernah dihitung sebagai income/expense — total saldo seluruh dompet
  tidak berubah karena transfer.
- Kartu total di halaman Dompet = jumlah seluruh saldo aktif. (Kartu "Total
  saldo" di Dashboard masih menampilkan selisih transaksi — lihat
  `docs/PROGRESS.md`.)

## Migrasi (dijalankan di `isar_service.dart`)

Isar Community 3.3.2 **tidak punya callback migrasi eksplisit**. Perubahan
aditif (koleksi baru, properti nullable baru) diotomasi Isar Core saat file DB
dibuka; migrasi *data* dilakukan aplikasi:

```text
Isar.open([TransactionModelSchema, WalletModelSchema, TransferModelSchema])
  └─ WalletMigration.run(isar)
       ├─ tidak ada transaksi walletUuid == null → selesai (0)
       ├─ ensureActiveWallet(isar)
       │    ├─ ada dompet default aktif → pakai itu
       │    ├─ ada dompet aktif lain    → pakai itu
       │    └─ tidak ada               → buat "Dompet Utama" (saldo awal 0)
       └─ set walletUuid = dompet tersebut untuk semua transaksi orphan
```

Sifat: **idempotent** (dijalankan berapa kali pun hasilnya sama) dan tidak
pernah mengubah `initialBalance` dompet yang sudah ada.

`WalletMigration.ensureActiveWallet(isar)` juga dipakai saat import data dari
Google Sheets sebagai fallback bila baris Sheet tidak menyebut dompet.

## State (Riverpod)

| Provider | Tipe | Isi |
| --- | --- | --- |
| `walletListProvider` | `AsyncNotifier` | semua dompet (untuk list/form) |
| `walletBalancesProvider` | turunan | `List<WalletBalance>` per dompet |
| `activeWalletsProvider` | `Provider` | dompet aktif saja |
| `defaultWalletProvider` | `Provider` | dompet default pertama |
| `transactionListProvider` | `AsyncNotifier` | transaksi (sudah ada) |
| `transferListProvider` | `AsyncNotifier` | transfer (baru di M2) |

- Form transaksi menyimpan `walletUuid` terpilih di state lokal dan mengisi
  default dari `defaultWalletProvider`.
- `walletBalancesProvider` menggabungkan `walletListProvider` +
  `transactionListProvider` + `transferListProvider` → setiap perubahan salah
  satunya langsung memperbarui seluruh tampilan saldo.

## Akses fitur transfer

- Dashboard (kartu saldo): tombol **Transfer** di samping tombol **Dompet**.
- Halaman Dompet: ikon transfer di app bar.
- Halaman Transfer: riwayat, tap untuk edit/detail, swipe untuk hapus
  (konfirmasi + Urungkan), FAB untuk buat baru.

## Interaksi dengan sync Google Sheets

M1/M2 **tidak** menambah kolom dompet maupun transfer ke Sheet. Saat pull, baris
Sheet masuk dengan `walletUuid == null` lalu ditautkan ke dompet fallback aktif
oleh `ensureActiveWallet`. Transfer tidak disinkronkan sama sekali. Perubahan
format Sheet adalah pekerjaan milestone berikutnya.

