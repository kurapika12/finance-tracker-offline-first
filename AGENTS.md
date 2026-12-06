# AGENTS.md

Panduan untuk AI/agent yang bekerja di repo **DuitKu** (`finance_tracker`).

## Perintah wajib

```bash
flutter pub get                          # sinkron dependensi
dart run build_runner build              # codegen Isar (.g.dart)
flutter analyze                          # harus "No issues found!"
dart format lib test                     # format kode sebelum selesai
flutter test -j 1                        # test (serial; lihat catatan Isar)
```

Setelah mengubah model Isar (`@collection` / `@Index` / properti), selalu
jalankan ulang `build_runner` lalu `flutter analyze` + `flutter test -j 1`.

## Konvensi

- **File `.g.dart`**: hasil codegen, jangan diedit manual kecuali menambahkan
  satu baris `// ignore_for_file: experimental_member_use` di baris pertama
  (generator tidak menyertakan lint itu). `build_runner` akan menghapus baris
  ini setiap regenerasi — tambahkan lagi.
- **State management**: Riverpod. Data jangka panjang pakai `AsyncNotifier`
  (`walletListProvider`, `transactionListProvider`), turunan ringan pakai
  `Provider`/`FutureProvider`. Jangan pakai `setState` untuk data Isar.
- **Struktur fitur**: `features/<nama>/{data,domain,presentation}` — model &
  repo di `data`, kelas murni (tanpa Isar/Riverpod) di `domain`, halaman +
  provider di `presentation`.
- **Kelas domain murni**: fungsi perhitungan (mis. `wallet_balance.dart`)
  tidak boleh menyentuh Isar/Flutter, agar bisa diuji tanpa database.
- **Bahasa**: komentar, nama variabel UI, dan dokumentasi memakai Bahasa
  Indonesia.
- **Test Isar**: pakai helper `test/isar_test_helper.dart`
  (`initIsarForTest()` + `openTestIsar()`). Test Isar harus jalan dengan
  `flutter test -j 1` (bila native lib harus diunduh, test paralel bisa
  berebut file).

## Batasan milestone

- Milestone **M1 (Multi-Wallet)**, **M2 (Transfer Antar-Dompet)**,
  **M3 (Fondasi Utang & Piutang)**, **M4 (Sistem Pembayaran Utang &
  Piutang)**, dan **M5 (Dashboard & Insight Integration)** selesai. Cicilan
  terjadwal, bunga/denda, PayLater, notifikasi jatuh tempo, integrasi Google
  Sheets per-dompet/per-transfer/per-catatan/per-pembayaran, dan anggaran
  **belum** dikerjakan — jangan tambahkan tanpa instruksi eksplisit.
- Transfer **bukan** pemasukan/pengeluaran: selalu koleksi terpisah
  (`TransferModel`), jangan pernah dimasukkan ke `TransactionModel`.
- Catatan utang/piutang juga koleksi terpisah (`DebtRecord`) — **tidak**
  boleh menjadi `TransactionModel`/`TransferModel`, dan **tidak** punya
  kolom status pelunasan: status diturunkan di `domain/debt_status.dart`
  dari `initialAmount` − Σ `DebtPayment`.
- Pembayaran juga koleksi terpisah (`DebtPayment`): **bukan**
  `TransactionModel`/`TransferModel`, **tidak** menyimpan sisa/status, dan
  mode pembayaran (`DebtPayment.mode`) **independen** dari mode catatan
  awal. Validasi sisa (Σ ≤ nominal) wajib dihitung di dalam `writeTxn`
  yang sama dengan penyimpanan (anti-race).
- Catatan dengan pembayaran tidak boleh diedit (`canEditDebt` — UI +
  guard di `updateDebt`); catatan terarsip tidak menerima pembayaran baru
  (riwayat read-only). Jangan melonggarkan aturan ini tanpa instruksi.
- Saldo dompet selalu **diturunkan** (`wallet_balance.dart`), tidak disimpan
  di model mana pun — jangan menambahkan kolom saldo berjalan. Dampak
  pembayaran hanya lewat `debtPaymentIn`/`debtPaymentOut`.
- Arsip catatan utang/piutang hanya menyembunyikan dari daftar aktif;
  jangan menghapus record maupun membatalkan dampak saldonya.
- **Dashboard & Analisa (M5)**: total saldo = `calculateTotalWalletBalance`
  (seluruh dompet termasuk arsip, bukan income−expense); Masuk/Keluar hanya
  dari `TransactionModel` lewat `filterAndSummarize`; sisa utang/piutang hanya
  dari `debtSummaryProvider` (`summarizeDebts` + `buildPaidTotals`). Filter
  periode wajib memakai `periodFilterProvider` + `PeriodFilterBar` yang sama
  di kedua halaman (ADR-016/017) — jangan membuat filter sendiri lagi.
- Perubahan schema transaksi/transfer/utang/pembayaran harus menjaga data
  lama tetap terbaca (lihat `docs/DECISIONS.md`).

## Verifikasi akhir tugas

1. `flutter analyze` → bersih.
2. `dart format lib test` → tanpa perubahan tersisa.
3. `flutter test -j 1` → semua lulus.
4. Perbarui `docs/PROGRESS.md` bila status milestone berubah.
