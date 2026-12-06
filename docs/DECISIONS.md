# Keputusan Desain (ADR ringkas)

Dokumen ini menyimpan keputusan penting beserta alasannya, terutama yang
memengaruhi data pengguna.

## ADR-001: Isar Community tanpa API migrasi eksplisit

**Status:** diterapkan (M1)

Isar Community 3.3.2 tidak menyediakan callback `migration`/`schemaVersion`
saat `Isar.open`. Yang tersedia hanya otomasi aditif dari Isar Core: koleksi
baru dan properti nullable baru ditambahkan tanpa kehilangan data.

**Konsekuensi:** migrasi _data_ (bukan schema) wajib ditulis di aplikasi dan
dijalankan setelah DB terbuka — `WalletMigration.run()` di
`lib/features/wallet/data/services/wallet_migration.dart`.

**Verifikasi:** `test/wallet_migration_test.dart` membuka DB yang dibuat model
legacy (`@Name('TransactionModel')`, tanpa `walletUuid`) lalu membukanya lagi
dengan skema baru, membuktikan data lama terbaca utuh.

## ADR-002: Saldo awal terpisah dari pemasukan

**Status:** diterapkan (M1)

`WalletModel.initialBalance` adalah saldo yang dimiliki pengguna sebelum mulai
mencatat. Rumusnya:

```text
saldo = initialBalance + Σ income − Σ expense
```

`initialBalance` **tidak** pernah masuk ke `Σ income`, sehingga kartu
pemasukan/analisa tidak membengkak hanya karena saldo awal diisi besar.

**Alternatif yang ditolak:** memperlakukan saldo awal sebagai transaksi
income khusus — membuat riwayat kotor (transaksi yang tidak pernah terjadi)
dan rumit saat edit saldo awal.

## ADR-003: Migrasi data lama memakai dompet default dengan saldo awal 0

**Status:** diterapkan (M1)

Seluruh transaksi lama (`walletUuid == null`) ditautkan ke satu dompet
("Dompet Utama" bila belum ada dompet) dengan `initialBalance = 0`.

**Alasan:** seluruh pemasukan/pengeluaran lama sudah ikut terhitung lewat
transaksi. Bila saldo historis ikut diisi sebagai `initialBalance`, hasilnya
terhitung dua kali. Dengan saldo awal 0, saldo akhir identik dengan saldo yang
ditampilkan aplikasi sebelum upgrade.

**Kondisi tambahan:** bila pengguna sudah punya dompet (mis. baru membuat satu
sebelum baris lama termigrasi), dompet default yang sudah ada yang dipakai dan
`initialBalance`-nya tidak disentuh.

## ADR-004: `walletUuid` nullable + index non-unique

**Status:** diterapkan (M1)

Properti `walletUuid` ditambahkan di akhir daftar properti (id 9) sehingga
id properti lama 0–8 tidak bergeser. Nullable agar data lama valid; index
non-unique karena satu dompet dipakai banyak transaksi.

## ADR-005: Minimal satu dompet aktif

**Status:** diterapkan (M1)

`archiveWallet` melempar `StateError` bila dompet terakhir akan diarsipkan.
Mengarsipkan dompet default otomatis memindahkan status default ke dompet
aktif lain. Tujuan: selalu ada dompet yang bisa dipakai untuk transaksi baru
dan import Sheet tanpa membuat dompet diam-diam.

## ADR-006: Sinkronisasi Sheets belum per-dompet & belum untuk transfer

**Status:** ditunda (tetap di luar cakupan M1 dan M2)

Sheet masih satu daftar datar tanpa kolom dompet, dan transfer sama sekali
belum disinkronkan (tidak punya `syncStatus`). Menambah kolom berarti mengubah
`apps_script/Code.gs` + header + konfigurasi ulang deploy, di luar cakupan
M1/M2. Konsekuensi sementara: baris Sheet masuk sebagai transaksi tanpa dompet
lalu ditautkan ke dompet fallback oleh `ensureActiveWallet`; transfer hanya
tersimpan lokal.

## ADR-007: Tidak ada pembatasan saldo negatif

**Status:** diterapkan (M2)

Sebelum M2 sudah jelas dari kode: form transaksi tidak pernah memeriksa saldo
saat menyimpan pengeluaran, dan halaman Dompet justru **menampilkan saldo
negatif berwarna merah** (`_WalletTile`). Kebijakan produknya adalah saldo
boleh minus.

Karena itu validasi transfer (`transfer_validation.dart`) hanya memeriksa:
dompet wajib, dompet berbeda, dan nominal > 0 — **tidak** memblokir transfer
yang membuat saldo asal negatif. Sebagai gantinya form menampilkan peringatan
non-blocking ("Saldo X akan menjadi Rp-…") agar pengguna sadar.

**Alternatif yang ditolak:** memblokir transfer bila saldo kurang — bertentangan
dengan perilaku aplikasi yang sudah ada dan membuat transfer tidak konsisten
dengan pengeluaran biasa.

## ADR-008: Transfer disimpan sebagai koleksi terpisah

**Status:** diterapkan (M2)

Transfer direpresentasikan sebagai `@collection TransferModel` dengan
`fromWalletUuid` + `toWalletUuid`, **bukan** sebagai `TransactionModel` bertipe
khusus. Alasan:

- laporan pemasukan/pengeluaran (Dashboard, Analisa) membaca
  `transactionListProvider` — transfer otomatis tidak pernah ikut terhitung;
- tidak perlu menambah tipe/enum yang bisa bocor ke filter kategori & sync
  Sheet;
- skema transfer tidak punya `syncStatus`, jadi tidak memicu jalur sync.

Kekurangan yang diterima: riwayat transfer tampil di halaman terpisah
(`TransferListPage`), bukan tergabung dengan riwayat transaksi.

## ADR-009: Saldo diturunkan, transfer atomik tanpa kolom saldo

**Status:** diterapkan (M2)

Tidak ada kolom saldo berjalan di `WalletModel` maupun di dompet tujuan.
`walletBalancesProvider` menghitung saldo saat dibaca dari dompet + transaksi +
transfer, sehingga:

- edit/hapus transaksi maupun transfer langsung konsisten di semua layar —
  tidak mungkin ada saldo tersimpan yang tertinggal;
- **atomikitas transfer terjamin per desain**: satu-satunya data yang ditulis
  adalah record transfer dalam satu `writeTxn` Isar. Kedua sisi ("asal
  berkurang" dan "tujuan bertambah") adalah turunan dari record yang sama, jadi
  mustahil terjadi setengah jadi. Bila proses gagal, seluruh transaksi Isar
  dibatalkan dan tidak ada perubahan apa pun;
- total saldo seluruh dompet selalu terjaga karena `+amount` dan `−amount`
  memakai nilai yang sama.

**Alternatif yang ditolak:** menyimpan saldo pada tiap dompet lalu memperbarui
dua record — membutuhkan transaksi lintas record, risiko selisih bila gagal di
tengah, dan menjadi sumber kebenaran kedua yang bisa tidak sinkron.

## ADR-010: Utang/piutang koleksi terpisah, arsip tidak mengubah saldo

**Status:** diterapkan (M3)

Catatan utang/piutang direpresentasikan sebagai `@collection DebtRecord`
terpisah dari `TransactionModel` dan `TransferModel`. Alasan:

- laporan pemasukan/pengeluaran membaca `transactionListProvider` — catatan
  utang/piutang otomatis tidak pernah ikut terhitung;
- tidak ada tipe/enum baru yang bisa bocore ke filter kategori & sync Sheet;
- tidak ada `syncStatus`, jadi tidak memicu jalur sync (Sheets di luar M3).

Dampak saldo **hanya** lewat mekanisme turunan M2: `WalletBalance.debtIn`
(debt terhubung → saldo dompet penerima bertambah) dan `WalletBalance.debtOut`
(receivable terhubung → saldo dompet sumber berkurang). Catatan mode
`unlinkedWallet` tidak pernah menyentuh saldo. Karena saldo diturunkan,
edit/hapus/arsip catatan selalu konsisten tanpa kolom saldo berjalan.

**Arsip tidak mengubah saldo:** `isArchived = true` hanya menyembunyikan
catatan dari daftar aktif — uang yang sudah berpindah tetap tercermin di
saldo dan histori tetap tersimpan (tidak ada penghapusan fisik di M3).

**Relasi memakai `walletUuid` (UUID stabil)**, bukan nama dompet, sehingga
rename dompet tidak memutus catatan. Aplikasi tidak punya "hapus dompet"
(hanya arsip), jadi referensi tidak pernah menggantung.

## ADR-011: Status utang/piutang diturunkan, bukan disimpan

**Status:** diterapkan (M3–M4)

Status (`Belum Dibayar` / `Sebagian` / `Lunas`) **tidak** menjadi kolom
database. Ia diturunkan dari `initialAmount` dan total pembayaran valid oleh
fungsi murni `computeDebtStatus` / `debtRemainingAmount` di
`lib/features/debt/domain/debt_status.dart`.

M3 belum punya pembayaran, jadi semua catatan berstatus `Belum Dibayar`
(`paidAmount` default `0`). M4 mewujudkannya tanpa mengubah bentuk fungsi:

- koleksi `DebtPayment` terpisah; `buildPaidTotals(payments)` menjumlahkan
  pembayaran per `DebtRecord.uuid` (satu kali pemindaian O(n));
- sisa/status dihitung dari `initialAmount − Σ pembayaran` — **tidak pernah**
  menyimpan `paidAmount`/sisa sebagai kolom;
- `canEditDebt(paidAmount)` menjadi gerbang edit: catatan dengan pembayaran
  tidak bisa diedit (ditegakkan di UI **dan** di `updateDebt` dalam `writeTxn`).

Tidak ada bunga, denda, maupun notifikasi jatuh tempo di milestone ini.

## ADR-012: Optimasi performa daftar & perhitungan saldo

**Status:** diterapkan (M3)

- Dashboard tidak lagi memakai `ListView(shrinkWrap: true)` di dalam
  `SliverToBoxAdapter` (yang membangun **semua** tile transaksi sekaligus).
  Kini memakai `SliverMainAxisGroup` + `SliverList` yang membangun item
  secara lazy — scroll tetap 60fps meski riwayat sudah puluhan ribu baris.
- `calculateWalletBalances` mengelompokkan transaksi/transfer/utang per
  `walletUuid` dalam satu pemindaian (O(n+m+k+w)) alih-alih menyaring
  ulang daftar untuk tiap dompet (O(w×(n+m+k))).

## ADR-013: Mode pembayaran independen dari mode catatan awal

**Status:** diterapkan (M4)

`DebtPayment.mode` dipilih **terpisah** dari `DebtRecord.mode`:

- catatan **tanpa dompet** tetap bisa dibayar lewat dompet (pembayaran
  `linkedWallet`) — saldo dompet ikut berubah padahal nominal awal tidak
  pernah masuk saldo;
- catatan **terhubung dompet** tetap bisa dibayar **tanpa** dompet
  (`unlinkedWallet`) — sisa catatan tercatat, tetapi saldo dompet tidak
  ikut berkurang;
- pembayaran selalu boleh memakai dompet **berbeda** dari dompet catatan
  (mis. utang dicatat masuk Tunai, tetapi dibayar dari BSI).

**Alasan:** dompet catatan menjelaskan dari mana uang awal masuk/keluar;
dompet pembayaran menjelaskan ke mana uang pembayaran mengalir — dua hal
berbeda yang bisa berubah secara independen.

**Konsekuensi UI:** bila mode pembayaran ≠ mode catatan awal, form
menampilkan info khusus dan detail menampilkan peringatan — agar pengguna
sadarmengapa saldo dompet tidak mencerminkan seluruh perpindahan uang.

**Alternatif yang ditolak:** memaksa mode pembayaran mengikuti mode catatan —
membuat catatan tanpa dompet mustahil dibayar lewat dompet (padahal uang
nyata berpindah) dan sebaliknya.

## ADR-014: Pembayaran koleksi terpisah, dampak saldo dari jenis catatan

**Status:** diterapkan (M4)

`DebtPayment` adalah `@collection` sendiri — satu catatan punya banyak
pembayaran. Seperti ADR-008/ADR-010, ini menjaga pembayaran **tidak** pernah
bocor ke laporan income/expense maupun daftar transfer.

Dampak saldo (turunan, `wallet_balance.dart`):

```text
saldo = initialBalance + income − expense + transferIn − transferOut
      + debtIn − debtOut + debtPaymentIn − debtPaymentOut
```

- `debtPaymentOut` = Σ pembayaran **utang** ber-mode `linkedWallet` ke dompet
  tersebut (uang keluar membayar kreditur);
- `debtPaymentIn` = Σ pembayaran **piutang** ber-mode `linkedWallet` ke
  dompet tersebut (uang masuk dari debitur);
- jenis dampak diambil dari **jenis catatan induknya**; pembayaran tanpa
  dompet tidak pernah menyentuh saldo;
- **anti-race:** validasi sisa (Σ pembayaran ≤ nominal awal) dihitung di
  dalam `writeTxn` yang sama dengan penyimpanan — Isar memblokir `writeTxn`
  lain, jadi dua pembayaran bersamaan tidak bisa sama-sama lolos;
- **edit/hapus pembayaran** menyesuaikan saldo otomatis karena saldo selalu
  diturunkan dari record yang tersimpan (ADR-009) — tanpa kolom saldo berjalan
  yang bisa tertinggal.

**Alternatif yang ditolak:** menyimpan `paidAmount` pada `DebtRecord` —
menjadi sumber kebenaran kedua yang harus diperbarui atomik bersama
pembayaran dan bisa tidak sinkron; juga membuat edit nominal berisiko
membuat total pembayaran melebihi nominal.

## ADR-015: Catatan terarsip tanpa pembayaran baru, catatan berbayar tanpa edit

**Status:** diterapkan (M4)

Dua aturan konsisten untuk melindungi riwayat:

1. **Catatan terarsip tidak menerima pembayaran baru** (edit/hapus pembayaran
   juga diblokir selama arsip). Arsip = sembunyikan dari kerja aktif;
   pengguna bisa mengaktifkan kembali bila perlu. Riwayat pembayaran lama
   tetap terlihat read-only, dan dampak saldo tetap utuh (ADR-010).
2. **Catatan dengan pembayaran tidak bisa diedit** (`canEditDebt`).
   Nominal awal adalah batas atas seluruh pembayaran — mengubahnya bisa
   membuat Σ pembayaran melebihi nominal. Ditegakkan ganda: tombol edit
   dinonaktifkan di UI, dan `updateDebt` melempar `StateError` di dalam
   `writeTxn` (cek ikut berlaku terhadap pembayaran yang baru masuk).

Arsip & hapus pembayaran sendiri tetap boleh — tidak ada penghapusan fisik
catatan, dan hapus pembayaran selalu lewat konfirmasi.

## ADR-016: Filter periode bersama untuk Dashboard & Analisa

**Status:** diterapkan (M5)

Kedua halaman memakai **satu** enum `PeriodFilter` (`today`, `last7Days`,
`thisMonth`, `lastMonth`, `allTime`) dan **satu** resolver murni
`resolvePeriodRange` di `lib/core/utils/period_filter.dart`, ditambah
`PeriodFilterBar` (chip) yang sama di `lib/core/widgets/period_filter_bar.dart`
dan state bersama `periodFilterProvider` (default `allTime`).

Aturan batas:

- rentang berupa interval setengah terbuka `[start, end)` dengan `end` =
  awal hari **sesudah** hari terakhir periode — transaksi pukul 23:59 pada
  hari terakhir tetap ikut, batas hari tidak pernah bolong;
- semua batas dihitung dari awal hari (lokal), tanpa sisa jam/detik;
- `resolvePreviousRange` menghasilkan rentang pembanding untuk tren
  (`null` untuk `allTime` — tidak ada "periode sebelumnya" yang setara
  dengan seluruh waktu).

**Alasan:** sebelum M5 tiap halaman punya filter sendiri (Analisa memakai
bulan berjalan, Dashboard tanpa filter) sehingga angka Masuk/Keluar bisa
berbeda antar layar hanya karena periode berbeda. Satu resolver membuat
angka identik dan mudah diuji (fungsi murni tanpa Flutter/Riverpod).

**Alternatif yang ditolak:** memakai filter bulanan seperti M0 di kedua
halaman — "Semua waktu" diperlukan agar riwayat historis lama tetap bisa
dianalisa.

## ADR-017: Sumber angka Dashboard & Analisa (total saldo, statistik, sisa utang)

**Status:** diterapkan (M5)

Setiap angka di Dashboard & Analisa punya **tepat satu** sumber, sehingga
tidak mungkin ada angka "palsu" atau berbeda antar layar:

1. **Total saldo** = `calculateTotalWalletBalance(walletBalancesProvider)` —
   penjumlahan saldo **seluruh** dompet, **termasuk dompet arsip**. Bukan
   selisih income−expense (angka lama yang menyesatkan — ADR-002: saldo awal
   bukan pemasukan). Arsip hanya menyembunyikan dari daftar aktif; uangnya
   tetap nyata (ADR-010). Transfer tidak mengubah total; utang/piutang &
   pembayaran hanya lewat `debtIn/debtOut/debtPaymentIn/debtPaymentOut`.
2. **Statistik Masuk/Keluar/Selisih** = `filterAndSummarize` di
   `lib/features/transaction/domain/transaction_summary.dart` — **hanya**
   `TransactionModel` (ADR-008/010/014: transfer, catatan utang/piutang, dan
   pembayaran tidak pernah masuk). Berlaku per periode **dan** per kategori
   yang sedang dipilih (WYSIWYG dengan daftar di bawahnya).
3. **Sisa utang/piutang** = `summarizeDebts(records, buildPaidTotals(payments))`
   lewat `debtSummaryProvider` — nominal awal **dikurangi** seluruh pembayaran
   valid, arsip tidak ikut hitungan aktif. Kartu `DebtSummaryCard` dipakai di
   Dashboard **dan** Analisa sehingga angkanya identik dengan halaman Utang &
   Piutang.
4. **Rasio pengeluaran** = `expense / income` **hanya bila `income > 0`**;
   selain itu `null` → ditampilkan "—" (label "Belum ada pemasukan") — tanpa
   `NaN`/`Infinity`. `growthRate` juga `null` bila periode sebelumnya ≤ 0.
5. **Tren/grafik** = `buildTrendBuckets`: rentang ≤ 45 hari → bucket harian
   (sejumlah hari pada rentang), selain itu bucket bulanan — hanya bulan yang
   punya data, maksimal 12 terakhir, sehingga data historis tetap tampil pada
   "Semua waktu" tanpa ratusan bucket kosong.

**Alternatif yang ditolak:** menampilkan "Total saldo" sebagai
income−expense (perilaku pra-M5) — menyesatkan karena saldo awal, saldo
dompet arsip, dan perpindahan antar dompet tidak tercermin.
