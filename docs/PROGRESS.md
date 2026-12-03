# Progress

Status pengembangan DuitKu per milestone.

| Milestone                                                                | Status        | Tanggal    |
| ------------------------------------------------------------------------ | ------------- | ---------- |
| M0 — Fondasi (dashboard, CRUD transaksi, analisa, profil, sync dua arah) | Selesai       | 2026-11    |
| M1 — Multi-Wallet Foundation                                             | Selesai       | 2026-12-03 |
| M2 — Integrasi Transaksi & Transfer Antar-Dompet                         | Selesai       | 2026-12-03 |
| M3 — Debt & Receivable Foundation                                        | **Selesai**   | 2026-12-03 |
| M4 — Pembayaran utang/piutang (belum dikerjakan)                         | Belum dimulai | —          |

## M3 — Debt & Receivable Foundation

### Audit awal M1/M2

Diverifikasi sebelum coding: `flutter analyze` bersih, 59 test lulus, pola
`{data,domain,presentation}` konsisten, saldo turunan M2
(`wallet_balance.dart` + `walletBalancesProvider`) siap diperluas, Insight
hanya membaca `transactionListProvider` (laporan aman), dan navigasi Profil
menjadi rumah menu non-cash-flow. Tidak ada masalah fundamental.

### Terpasang

- **Model `DebtRecord`** (`lib/features/debt/data/models/`): uuid unik,
  `type` (`debt`/`receivable`), `personName`, `initialAmount`, `borrowedAt`,
  `dueAt?`, `note?`, `mode` (`linkedWallet`/`unlinkedWallet`), `walletUuid?`
  (UUID stabil), `isArchived`, createdAt/updatedAt. Koleksi terpisah dari
  transaksi & transfer; tanpa `syncStatus` (Sheets di luar M3).
- **Domain murni**:
  - `debt_validation.dart` — nama wajib, nominal > 0, dompet wajib untuk mode
    terhubung, hanya dompet aktif (dompet arsip milik catatan diedit tetap
    diterima), parse format ribuan.
  - `debt_status.dart` — `computeDebtStatus` (Belum Dibayar/Sebagian/Lunas),
    `debtRemainingAmount`, `canEditDebt`, `summarizeDebts` — semua tanpa field
    status di DB, siap menerima `paidAmount` dari M4 (ADR-011).
- **Repository + provider**: `DebtRecordRepositoryImpl` (satu `writeTxn` per
  operasi, urut `borrowedAt` desc, arsip tanpa hapus fisik),
  `debtRepositoryProvider`, `debtListProvider` (`AsyncNotifier` dengan
  add/update/setArchived).
- **Saldo**: `WalletBalance` punya `debtIn`/`debtOut`;
  `walletBalancesProvider` kini menggabungkan dompet + transaksi + transfer +
  utang/piutang. Debt terhubung menambah saldo penerima, receivable terhubung
  mengurangi saldo sumber, catatan tanpa dompet tidak berdampak, arsip tetap
  berdampak (uang sudah berpindah), dan tidak ada satu pun yang masuk
  `income`/`expense` (ADR-010).
- **UI**:
  - `DebtListPage` — dua tab Utang/Piutang, kartu ringkasan (sisa utang,
    sisa piutang, jumlah catatan aktif), daftar per jenis (nama orang, tanggal,
    status chip, indikator dompet/tanpa dompet, sisa nominal), tombol arsip
    di app bar, FAB tambah, loading/error/empty state.
  - `DebtFormPage` — nominal format ribuan, nama orang, mode chips
    (Terhubung/Tanpa dompet), pemilih dompet dengan saldo saat dipilih +
    label "Dompet penerima"/"Dompet sumber", tanggal pinjam, jatuh tempo
    opsional (bisa dihapus), catatan, peringatan non-blocking saldo negatif
    (ADR-007), empty-state "belum ada dompet" dengan jalan keluar ke mode
    tanpa dompet.
  - `DebtDetailPage` — seluruh informasi, sisa + status, edit, arsip/aktifkan.
  - Akses: menu **"Utang & Piutang"** di halaman Profil (dengan jumlah
    catatan aktif).
- **Performa (anti-lag)**: dashboard tidak lagi memakai
  `ListView(shrinkWrap)` — kini `SliverMainAxisGroup` + `SliverList` lazy;
  `calculateWalletBalances` mengelompokkan per `walletUuid` dalam satu
  pemindaian (ADR-012).

### Test

`flutter test -j 1` → **92 lulus** (59 dari M0–M2 + 33 baru di M3).

- `test/debt_record_test.dart` — 18 test: buat debt/receivable, uuid ganda
  ditolak, edit + `updatedAt`, validasi nama/nominal/mode, hanya dompet
  aktif, arsip menjaga histori, fungsi status (belum/sebagian/lunas, sisa,
  canEdit), ringkasan, parse nominal.
- `test/debt_balance_test.dart` — 9 test: debt + saldo, receivable − saldo,
  tanpa dompet tidak berubah, arsip tetap berdampak, edit konsisten,
  bukan income/expense, integrasi tx+transfer+debt, transfer tak terganggu,
  DB era M0 utuh dengan 4 koleksi.
- `test/debt_list_page_test.dart` — 6 widget test: loading, empty Utang,
  empty Piutang, daftar (nama/status/sisa/aktif), arsip toggle, error state.

### Belum dikerjakan (batas M3)

- Pembayaran, cicilan/pembayaran sebagian, pelunasan, notifikasi jatuh tempo,
  bunga & denda.
- Sync Google Sheets untuk dompet, transfer, maupun utang/piutang.
- Perubahan besar pada dashboard & Insight (hanya optimasi performa).
- Kartu "Total saldo" di Dashboard masih menampilkan selisih
  pemasukan−pengeluaran transaksi (bukan saldo dompet).

### Technical debt (menyusul M1/M2)

- `pubspec.yaml` version `1.0.0+1` sedangkan UI Profil menampilkan `v1.3.0`.
- `README.md` masih menyimpan blok catatan lama di akhir file.
- Baris `// ignore_for_file: experimental_member_use` di tiap `*.g.dart`
  harus ditambahkan ulang setiap `build_runner`.
- Belum ada widget test untuk halaman **form** transfer & form utang/piutang
  (daftar sudah punya widget test).

## M2 — Integrasi Transaksi & Transfer Antar-Dompet

### Audit awal M1

Diverifikasi sebelum coding: `flutter analyze` bersih, 26 test lulus, form
transaksi sudah memilih dompet (default otomatis), `walletUuid` nullable +
migrasi jalan, saldo diturunkan. Tidak ada masalah fundamental — M1 layak
dilanjutkan tanpa perbaikan.

### Terpasang

- **Integrasi dompet ↔ transaksi (finalisasi M1)**: form pemasukan/pengeluaran
  wajib memilih dompet, default otomatis, hanya dompet aktif yang bisa dipilih,
  edit/hapus transaksi langsung mengubah saldo karena saldo diturunkan.
- **Model `TransferModel`** (`lib/features/transfer/data/models/`): uuid unik,
  `fromWalletUuid`, `toWalletUuid`, amount, date, catatan opsional,
  createdAt/updatedAt. Koleksi terpisah — transfer **bukan** income/expense dan
  **tidak** punya `syncStatus` (sync Sheets di luar cakupan M2).
- **Validasi murni** (`transfer/domain/transfer_validation.dart`): asal &
  tujuan wajib, tidak boleh sama, nominal > 0, dompet harus tersedia.
- **Repository + provider**: `TransferRepositoryImpl` (semua operasi dalam satu
  `writeTxn`), `transferRepositoryProvider`, `transferListProvider`
  (`AsyncNotifier` dengan add/update/delete/restore).
- **Saldo**: `WalletBalance` kini punya `transferIn`/`transferOut`;
  `walletBalancesProvider` menggabungkan dompet + transaksi + transfer sebagai
  **satu-satunya** sumber perhitungan saldo.
- **UI**:
  - `TransferFormPage` — dropdown dompet asal/tujuan (+ tombol tukar), nominal
    format ribuan, tanggal, catatan; peringatan non-blocking bila saldo asal
    akan negatif; empty-state "butuh minimal 2 dompet".
  - `TransferListPage` — riwayat (`A → B`, nominal, tanggal, catatan), tap untuk
    edit/detail, swipe hapus dengan konfirmasi + Urungkan, loading/error/empty
    state, FAB buat transfer.
  - Akses: tombol **Transfer** di kartu saldo Dashboard dan ikon di app bar
    halaman Dompet.

### Test

`flutter test -j 1` → **59 lulus** (28 dari M1/M0 + 31 baru di M2).

- `test/transfer_validation_test.dart` — 10 test: dompet sama ditolak,
  nominal 0/negatif/null ditolak, dompet arsip ditolak, parse format ribuan.
- `test/transfer_repository_test.dart` — 6 test: simpan/baca, urut tanggal,
  edit + `updatedAt`, hapus, uuid tak dikenal aman.
- `test/transfer_balance_test.dart` — 12 test: pemasukan/pengeluaran ke dompet
  yang dipilih, isolasi antar dompet, edit/hapus transaksi, transfer asal +
  tujuan, total tidak berubah, transfer bukan income/expense, edit/hapus
  transfer, data lama termigrasi tidak dihitung ganda + transfer setelah
  migrasi.
- `test/transfer_list_page_test.dart` — 5 widget test: loading, empty state
  (kurang 2 dompet / belum ada transfer), riwayat `A → B` + nominal, error
  state.

### Belum dikerjakan (batas M2)

- Utang/piutang, cicilan, bunga/denda.
- Sync Google Sheets untuk dompet & transfer.
- Kartu "Total saldo" di Dashboard masih menampilkan selisih
  pemasukan−pengeluaran transaksi (bukan saldo dompet) — total saldo dompet
  sejati ada di halaman Dompet.

### Technical debt (menyusul M1)

- `pubspec.yaml` version `1.0.0+1` sedangkan UI Profil menampilkan `v1.3.0`.
- `README.md` masih menyimpan blok catatan lama di akhir file.
- Baris `// ignore_for_file: experimental_member_use` di tiap `*.g.dart`
  harus ditambahkan ulang setiap `build_runner`.
- Belum ada widget test untuk halaman **form** transfer (riwayat sudah ada
  widget test).

## M1 — Multi-Wallet Foundation

### Terpasang

- **Model `WalletModel`** (`lib/features/wallet/data/models/`): uuid unik,
  nama, `WalletType` (cash/bank/eWallet/savings/other), **saldo awal**,
  status arsip & default, timestamp.
- **`TransactionModel.walletUuid`** nullable ber-index → data lama tetap
  terbaca, transaksi baru selalu punya dompet.
- **Migrasi otomatis** (`wallet_migration.dart`) dijalankan saat DB dibuka:
  transaksi lama tanpa dompet ditautkan ke "Dompet Utama" dengan saldo awal 0
  (tidak ada penghitungan ganda), idempotent.
- **Perhitungan saldo** (`wallet_balance.dart`, murni): saldo = saldo awal +
  pemasukan − pengeluaran; saldo awal tidak pernah dihitung sebagai income.
- **Repository + provider**: CRUD dompet, arsip/aktifkan, set default, daftar
  saldo gabungan wallet + transaksi.
- **UI**: halaman daftar dompet (total + aktif + arsip), form tambah/edit
  dompet, pemilihan dompet di form transaksi, label nama dompet di riwayat,
  menu "Dompet saya" di Profil.
- **Aturan bisnis**: minimal satu dompet aktif; dompet default otomatis
  dipindahkan bila diarsipkan; dompet pertama otomatis jadi default.

### Test

`flutter test -j 1` → **26 lulus** (balance, repository, migrasi skema+data,
widget lama).

- `test/wallet_balance_test.dart` — rumus saldo & isolasi per dompet.
- `test/wallet_repository_test.dart` — CRUD, default, arsip, saldo awal.
- `test/wallet_migration_test.dart` — upgrade skema DB lama (model legacy
  `@Name('TransactionModel')`), penautan data lama, idempotensi.
- `test/isar_test_helper.dart` — helper instance Isar terisolir per test.
