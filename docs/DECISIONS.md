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
