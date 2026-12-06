# Arsitektur — Multi-Wallet, Transfer, Utang/Piutang & Dashboard/Insight

Dokumen ini menjelaskan bagaimana fitur dompet (M1), transfer antar-dompet
(M2), utang/piutang (M3), pembayaran utang/piutang (M4), serta integrasi
Dashboard & Insight (M5) menempel ke arsitektur DuitKu yang sudah ada.
Gambaran umum proyek ada di `README.md`.

## Struktur fitur

```text
lib/core/                          # bersama lintas fitur (M5)
  utils/period_filter.dart         # PeriodFilter + PeriodRange + resolver (murni)
  widgets/period_filter_bar.dart   # chip 5 preset periode (Dashboard & Analisa)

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
    providers/wallet_balances_provider.dart # wallet + tx + transfer + debt
    pages/wallet_list_page.dart
    pages/wallet_form_page.dart

lib/features/transfer/                # M2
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

lib/features/debt/                    # M3 (utang & piutang) + M4 (pembayaran)
  data/
    models/debt_record_model.dart     # @collection DebtRecord (+ .g.dart)
    models/debt_payment_model.dart    # @collection DebtPayment (+ .g.dart, M4)
    repositories/debt_record_repository_impl.dart  # satu writeTxn per operasi
    repositories/debt_record_repository_provider.dart
    repositories/debt_payment_repository_impl.dart # Σ sisa di dalam writeTxn
    repositories/debt_payment_repository_provider.dart
  domain/
    debt_repository.dart              # kontrak (abstract, tanpa Isar)
    debt_payment_repository.dart      # kontrak pembayaran (abstract)
    debt_validation.dart              # validasi murni + parse nominal
    debt_payment_validation.dart      # validasi pembayaran murni (M4)
    debt_status.dart                  # status/sisa/ringkasan + buildPaidTotals
  presentation/
    providers/debt_list_provider.dart           # AsyncNotifier<List<DebtRecord>>
    providers/debt_payment_list_provider.dart   # AsyncNotifier<List<DebtPayment>>
    providers/debt_summary_provider.dart        # AsyncValue<DebtSummary> (M5)
    widgets/debt_summary_card.dart              # kartu sisa bersama (M5)
    widgets/debt_form_widgets.dart              # card/label/chip/picker bersama
    pages/debt_list_page.dart                   # tab Utang/Piutang + arsip
    pages/debt_form_page.dart                   # tambah/edit catatan
    pages/debt_detail_page.dart                 # detail + riwayat pembayaran
    pages/debt_payment_form_page.dart           # catat/edit/hapus pembayaran

lib/features/transaction/             # M0 + M5 (statistik Dashboard/Analisa)
  domain/
    transaction_summary.dart          # filterAndSummarize + trend (murni, M5)
  presentation/
    providers/period_filter_provider.dart # state filter periode bersama (M5)
    pages/transaction_history_page.dart   # Dashboard (tab beranda)

lib/features/insight/                 # M0 + M5 (rework halaman Analisa)
  presentation/pages/insight_page.dart    # rasio, rata-rata, tren, kategori
```

Pola yang sama dengan fitur `transaction`: `domain` murni (bisa diuji tanpa
database), `data` menyimpan detail Isar, `presentation` berisi Riverpod +
halaman.

## Model data

```text
WalletModel      TransactionModel (M1)  TransferModel (M2)  DebtRecord (M3)
├─ uuid @Index   ├─ …properti lama      ├─ uuid @Index      ├─ uuid @Index
├─ name          └─ walletUuid String?  ├─ fromWalletUuid   ├─ type   @enumerated
├─ type @enum       @Index (id 9)       ├─ toWalletUuid     ├─ personName
├─ initialBalance                       ├─ amount           ├─ initialAmount
├─ isArchived / isDefault               ├─ date             ├─ borrowedAt
└─ createdAt / updatedAt                ├─ String? note     ├─ DateTime? dueAt
                                        └─ createdAt/       ├─ String? note
                                            updatedAt       ├─ mode   @enumerated
                                                            ├─ String? walletUuid
                                                            ├─ isArchived
                                                            └─ createdAt/updatedAt

DebtPayment (M4 — satu catatan punya banyak pembayaran)
├─ uuid @Index (unique)
├─ debtRecordUuid @Index        # relasi ke DebtRecord.uuid (UUID stabil)
├─ amount                       # > 0, ≤ sisa nominal catatan
├─ date                         # tanggal pembayaran
├─ mode @enumerated             # linkedWallet / unlinkedWallet (independen)
├─ String? walletUuid           # wajib terisi saat linked, null saat unlinked
├─ String? note
└─ createdAt / updatedAt
```

- `walletUuid` di transaksi **nullable dan tidak unique**: data lama tetap
  terbaca, banyak transaksi menunjuk satu dompet, `null` = "belum termigrasi".
- `TransferModel` terpisah: tidak punya `type` maupun `syncStatus`.
- `DebtRecord` juga terpisah dari transaksi & transfer: `type`
  (`debt`/`receivable`) hanya berlaku di dalam koleksinya, `walletUuid` nullable
  (`null` = mode `unlinkedWallet`), dan **tidak menyimpan status pelunasan**
  maupun saldo (lihat ADR-010/011).
- `DebtPayment` terpisah dari `DebtRecord` (satu-ke-banyak) dan dari
  transaksi/transfer: pembayaran bukan income/expense/transfer (ADR-014).
  Sisa nominal **tidak** disimpan — selalu `initialAmount − Σ pembayaran`.

## Alur saldo

```text
saldo dompet = initialBalance
             + Σ income  (transaksi tipe income  dengan walletUuid == uuid)
             − Σ expense (transaksi tipe expense dengan walletUuid == uuid)
             + Σ transfer masuk (toWalletUuid == uuid)
             − Σ transfer keluar (fromWalletUuid == uuid)
             + Σ utang terhubung   (debt      mode linked, walletUuid == uuid)
             − Σ piutang terhubung (receivable mode linked, walletUuid == uuid)
             + Σ pembayaran piutang terhubung (record receivable, linked)
             − Σ pembayaran utang   terhubung (record debt,      linked)
```

- `domain/wallet_balance.dart` menghitung semuanya tanpa menyentuh Isar:
  `calculateWalletBalance`, `calculateWalletBalances`,
  `calculateTotalWalletBalance`.
- **Satu sumber perhitungan**: tidak ada kolom saldo tersimpan, sehingga
  edit/hapus transaksi, transfer, catatan, maupun pembayaran otomatis
  konsisten (ADR-008/009/010/014).
- `initialBalance` tidak pernah dihitung sebagai pemasukan; transfer tidak
  pernah dihitung sebagai income/expense; **utang/piutang dan pembayarannya
  juga tidak** — dampaknya hanya melalui `debtIn`/`debtOut`/
  `debtPaymentIn`/`debtPaymentOut`.
- Jenis dampak pembayaran diambil dari **jenis catatan induknya**: membayar
  utang mengurangi saldo dompet sumber, menerima pembayaran piutang menambah
  saldo dompet tujuan. Pembayaran `unlinkedWallet` tidak menyentuh saldo.
- Arsip catatan utang/piutang **tidak** membatalkan dampak saldonya.
- Catatan `unlinkedWallet` tidak pernah masuk perhitungan mana pun.
- **Total saldo** (kartu Dashboard M5 & kartu halaman Dompet) =
  `calculateTotalWalletBalance` atas **seluruh** dompet termasuk arsip —
  bukan selisih transaksi (ADR-017).

## Statistik Dashboard & Analisa (M5)

Setiap angka punya satu sumber (ADR-016/017):

```text
Total saldo      = calculateTotalWalletBalance(walletBalancesProvider)
                   (seluruh dompet, termasuk arsip)
Masuk / Keluar   = filterAndSummarize(transactions, range, category)
                   (hanya TransactionModel — transfer/utang/piutang/pembayaran
                    tidak pernah masuk)
Selisih          = income − expense pada periode + kategori terpilih
Sisa utang/piutang= summarizeDebts(records, buildPaidTotals(payments))
                   lewat debtSummaryProvider → DebtSummaryCard (bersama)
Rasio            = expense / income bila income > 0, selain itu "—"
Tren             = growthRate vs resolvePreviousRange (null untuk allTime)
Grafik           = buildTrendBuckets (harian ≤ 45 hari, bulanan maks 12)
```

- Filter periode memakai `periodFilterProvider` + `PeriodFilterBar` yang
  sama di kedua halaman — angka identik selama periode & kategori sama.
- Kartu `DebtSummaryCard` dipakai di Dashboard **dan** Analisa sehingga
  angka sisa selalu sama dengan halaman Utang & Piutang.

## Status & pembayaran utang/piutang (M4)

`domain/debt_status.dart` (murni): `computeDebtStatus(initialAmount,
paidAmount)` → `Belum Dibayar`/`Sebagian`/`Lunas`; `debtRemainingAmount`,
`canEditDebt`, `buildPaidTotals` (Σ pembayaran per catatan),
`summarizeDebts(records, paidTotals)`. Tidak ada kolom status maupun
`paidAmount` di database — selalu diturunkan dari `DebtRecord` +
`DebtPayment` (ADR-011).

`domain/debt_payment_validation.dart` (murni) memeriksa: nominal > 0; Σ
pembayaran ≤ nominal awal; catatan lunas/terarsip ditolak; mode linked wajib
dompet aktif, unlinked wajib `walletUuid = null`. Fungsi yang sama dipanggil
oleh form **dan** repository — repository memanggilnya **di dalam
`writeTxn`** sehingga cek sisa tidak bisa dilewati oleh dua pembayaran
bersamaan (anti-race, ADR-014).

## Migrasi (dijalankan di `isar_service.dart`)

Isar Community 3.3.2 **tidak punya callback migrasi eksplisit**. Perubahan
aditif (koleksi baru, properti nullable baru) diotomasi Isar Core saat file DB
dibuka; migrasi *data* dilakukan aplikasi:

```text
Isar.open([TransactionModelSchema, WalletModelSchema, TransferModelSchema,
           DebtRecordSchema, DebtPaymentSchema])
  └─ WalletMigration.run(isar)
       ├─ tidak ada transaksi walletUuid == null → selesai (0)
       ├─ ensureActiveWallet(isar)
       │    ├─ ada dompet default aktif → pakai itu
       │    ├─ ada dompet aktif lain    → pakai itu
       │    └─ tidak ada               → buat "Dompet Utama" (saldo awal 0)
       └─ set walletUuid = dompet tersebut untuk semua transaksi orphan
```

Sifat: **idempotent** dan tidak pernah mengubah `initialBalance` dompet yang
sudah ada. Penambahan `DebtRecordSchema` (M3) dan `DebtPaymentSchema` (M4)
murni aditif — data lama aman.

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
| `transferListProvider` | `AsyncNotifier` | transfer (M2) |
| `debtListProvider` | `AsyncNotifier` | utang/piutang (M3) |
| `debtPaymentListProvider` | `AsyncNotifier` | pembayaran (M4) |
| `debtSummaryProvider` | `Provider` | `AsyncValue<DebtSummary>` sisa utang/piutang (M5) |
| `periodFilterProvider` | `StateProvider` | filter periode bersama, default `allTime` (M5) |

- Form transaksi menyimpan `walletUuid` terpilih di state lokal dan mengisi
  default dari `defaultWalletProvider`.
- `walletBalancesProvider` menggabungkan `walletListProvider` +
  `transactionListProvider` + `transferListProvider` + `debtListProvider` +
  `debtPaymentListProvider` → setiap perubahan salah satunya langsung
  memperbarui seluruh tampilan saldo.
- `debtSummaryProvider` menggabungkan `debtListProvider` +
  `debtPaymentListProvider` → ringkasan sisa selalu sama dengan halaman
  Utang & Piutang.

## Akses fitur

- **Transfer**: tombol di kartu saldo Dashboard + ikon app bar halaman Dompet;
  riwayat, tap edit, swipe hapus (konfirmasi + Urungkan).
- **Utang & Piutang**: menu "Utang & Piutang" di halaman Profil → dua tab
  (Utang/Piutang), ringkasan sisa + jumlah aktif, daftar per jenis, FAB tambah,
  tap → detail (edit/arsip), tombol arsip di app bar untuk melihat histori.
  Form memilih mode `linkedWallet`/`unlinkedWallet`; dompet penerima (debt)
  / sumber (receivable) menampilkan saldo saat dipilih.
- **Pembayaran** (M4): dari detail catatan → seksi "Riwayat Pembayaran" +
  tombol **Catat pembayaran** (hanya catatan aktif belum lunas). Form
  menampilkan sisa sebelum pembayaran, tanggal, mode independen (label
  "Dompet sumber" untuk utang / "Dompet tujuan penerimaan" untuk piutang),
  info bila mode berbeda dari catatan awal, dan (saat edit) tombol **Hapus
  pembayaran** dengan konfirmasi. Edit catatan dinonaktifkan bila sudah ada
  pembayaran; catatan terarsip menampilkan riwayat read-only tanpa aksi.
- **Dashboard & Analisa** (M5): chip filter periode (Hari ini … Semua waktu)
  di kedua halaman; Dashboard menampilkan total saldo seluruh dompet,
  Masuk/Keluar/Selisih per periode+kategori, ringkasan sisa utang/piutang
  (`DebtSummaryCard`), dan ringkasan dompet aktif; Analisa menampilkan rasio
  pengeluaran, rata-rata harian/bulanan, pengeluaran terbesar, kategori
  pemasukan & pengeluaran teratas, kartu tren vs periode sebelumnya, grafik
  batang, ringkasan utang/piutang, dan saran berbasis data.

## Interaksi dengan sync Google Sheets

M1–M5 **tidak** menambah kolom dompet, transfer, utang/piutang, maupun
pembayaran ke Sheet. Saat pull, baris Sheet masuk dengan `walletUuid == null`
lalu ditautkan ke dompet fallback aktif oleh `ensureActiveWallet`. Transfer,
catatan utang/piutang, dan pembayaran tidak disinkronkan sama sekali.
Perubahan format Sheet adalah pekerjaan milestone berikutnya.

