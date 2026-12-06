# DuitKu — Aplikasi Pencatat Keuangan Harian

DuitKu adalah aplikasi Flutter untuk mencatat pemasukan dan pengeluaran harian.
Data tersimpan lokal (offline-first) di database Isar dan otomatis di-sync ke
Google Sheets via Google Apps Script saat online.

## Fitur

- **Dashboard** — sapaan pagi/siang/sore/malam + nama user, kartu saldo
  (total, masuk, keluar), filter transaksi per kategori (chip),
  badge status sync per item, banner offline & banner pending,
  hapus dengan konfirmasi + undo, tombol sync manual.
- **Tambah / Edit transaksi** — pilihan tipe Pemasukan/Pengeluaran,
  nominal dengan format ribuan Indonesia + quick amount,
  date-picker (bisa catat tanggal lampau), kategori berupa chip berikon
  (+ opsi "Lainnya" custom), catatan opsional, guard anti double-submit.
- **Analisa** — ringkasan otomatis lokal (bukan AI eksternal): filter bulan
  (default **Semua bulan**), rasio pengeluaran + status Sehat/Cukup/Perlu
  perhatian, statistik pemasukan/pengeluaran sesuai periode, rata-rata
  belanja, pengeluaran terbesar, bar kategori teratas, tren vs bulan
  sebelumnya, dan kartu saran/insight yang lebih kontekstual.
- **Profil** — nama panggilan persisten (SharedPreferences), jumlah transaksi,
  dan info "mencatat sejak".
- **Multi-Wallet** — beberapa dompet (tunai, bank, e-wallet, tabungan, lain),
  saldo awal terpisah dari pemasukan, arsip/aktifkan, penanda dompet default,
  pilihan dompet di form transaksi, label dompet di riwayat, dan kartu saldo
  per dompet. Data lama otomatis dimigrasi ke "Dompet Utama" saat aplikasi
  pertama kali dibuka versi baru (lihat `docs/DECISIONS.md`).
- **Transfer antar-dompet** — pindahkan uang dari satu dompet ke dompet lain
  (dompet asal/tujuan, nominal, tanggal, catatan) dengan riwayat yang bisa
  diedit/dihapus. Transfer bukan pemasukan/pengeluaran dan tidak mengubah
  total saldo seluruh dompet. Akses dari tombol **Transfer** di kartu saldo
  Dashboard dan halaman Dompet.
- **Utang & Piutang** — catat pinjaman langsung: utang (kamu meminjam) dan
  piutang (kamu meminjamkan), lengkap dengan nama orang, tanggal, jatuh tempo
  opsional, dan status (Belum Dibayar/Sebagian/Lunas). Dua mode pencatatan:
  **terhubung dompet** (saldo ikut bertambah/berkurang) atau **tanpa dompet**
  (hanya catatan kewajiban). Arsip menjaga histori. Akses dari menu
  **Utang & Piutang** di Profil.
- **Pembayaran utang/piutang** — cicilan sebagian maupun pelunasan lewat
  detail catatan: riwayat pembayaran (nominal, tanggal, mode, dompet),
  sisa nominal selalu dihitung dari total pembayaran, mode pembayaran
  bebas (terhubung/tanpa dompet) walau berbeda dari catatan awal, edit &
  hapus pembayaran dengan konfirmasi. Pembayaran terhubung menyesuaikan
  saldo dompet sumber (utang) / tujuan (piutang) tanpa menjadi
  pemasukan/pengeluaran.
- **Sync dua arah** — data lokal di-push ke Google Sheets dan data baru di
  Sheet otomatis ditarik ke aplikasi saat online / saat tombol sync ditekan.
  Satu pintu sync per UUID (in-flight set) mencegah POST ganda, auto-retry
  saat startup & koneksi pulih, `updatedAt` tidak tertimpa oleh update status
  sync. Sisi server (Apps Script) memakai `LockService` + upsert by UUID
  agar idempoten.
- **Branding** — nama "DuitKu" (`com.duitku.app`), app icon + native splash
  custom (`assets/icon/app_icon.png`, `assets/splash/splash_logo.png`),
  tema Material 3 seed teal.
- **Startup cepat** — `runApp` langsung tanpa await; locale `id_ID` diinit
  lazy di background dengan fallback aman; tab Analisa/Profil lazy-load.

## Arsitektur

```text
lib/
  main.dart                      # entry point, ProviderScope + HomeShellPage
  core/
    database/                    # openIsar + isarProvider
    network/                     # connectivity check + stream isOnline
    utils/                       # greeting, locale gate, thousand formatter
  features/
    home/                        # bottom nav: Dashboard | Analisa | Profil
    transaction/                 # data (Isar, repo, sync) + domain + UI
    wallet/                      # Multi-Wallet: model, migrasi, saldo, UI
    transfer/                    # Transfer antar-dompet: model, validasi, UI
    debt/                        # Utang/piutang + pembayaran: model, status, UI
    insight/                     # halaman Analisa (ringkasan lokal)
    profile/                     # nama user persisten + halaman Profil
```

Dokumentasi lebih rinci: [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)
(detail fitur dompet), [`docs/DECISIONS.md`](docs/DECISIONS.md) (keputusan
desain & alasan), [`docs/PROGRESS.md`](docs/PROGRESS.md) (status milestone),
[`AGENTS.md`](AGENTS.md) (panduan kerja untuk AI/agent).

- State management: **Riverpod** (`Provider`, `FutureProvider`,
  `StateProvider`, `AsyncNotifierProvider`).
- Database lokal: **Isar** (`TransactionModel`, UUID sebagai key logis,
  `isarId` auto-increment internal, status `pending/synced/failed`).
- Sync: `POST` JSON ke Apps Script Web App untuk upsert/delete dan `GET
?action=pull` untuk menarik data dari Sheet. Timeout 15 dtk, sukses jika
  HTTP 200/302.

## Prasyarat

- Flutter 3.44+ (Dart 3.12+), Android SDK 36, JDK 17+.
  Repo ini memakai JDK bawaan Android Studio (`jbr`):
  `flutter config --jdk-dir="D:\Program Files\Android\jbr"`.
- Perangkat/emulator Android untuk `flutter run`.

## Menjalankan

```bash
flutter pub get
flutter run                # debug
flutter run --release      # release (pakai debug key bila key.properties absen)
```

Analisis statis & test:

```bash
flutter analyze
dart format lib test
flutter test -j 1          # serial: test Isar perlu unduh native lib
```

Setelah mengubah model Isar, regenerasi skema dulu:

```bash
dart run build_runner build
```

## Konfigurasi sync (Google Sheets)

1. Buka Spreadsheet target, lalu **Extensions > Apps Script**.
2. Ganti isi `Code.gs` dengan file [`apps_script/Code.gs`](apps_script/Code.gs)
   dari repo ini.
3. Deploy sebagai Web App → **Deploy > New deployment > Web app**.
   - Execute as: **Me**
   - Who has access: **Anyone**
4. Salin URL `/exec` ke `kGoogleAppsScriptUrl` di
   `lib/features/transaction/data/services/sync_service_provider.dart`.
5. **Deploy ulang → New version** setiap mengubah kode Apps Script,
   kalau tidak URL lama yang tetap jalan.

Script mendukung dua arah:

- `POST` tanpa action / `upsert` → tambah/update baris berdasarkan UUID.
- `POST` `{"action":"delete","uuid":"..."}` → hapus baris.
- `GET ?action=pull` (atau `POST` action `pull`) → kirim semua baris ke app.

Data manual di Sheet tidak perlu diinput ulang. Script membaca header
dengan nama Indonesia/Inggris (`Tanggal`/`Date`, `Tipe`/`Type`,
`Jumlah`/`Nominal`/`Amount`, `Kategori`/`Category`, `Catatan`/`Note`,
termasuk kolom terpisah `Pemasukan` & `Pengeluaran`), lalu otomatis
menambahkan kolom `uuid` dan mengisinya untuk baris lama. Saat aplikasi
dibuka atau tombol sync ditekan, data baru di Sheet akan ikut masuk ke
database lokal.

Nama tab default adalah `Sheet1`. Jika tab Spreadsheet-mu berbeda, ubah
`SHEET_NAME` di bagian atas `Code.gs`.

## Build release Android

```bash
flutter build appbundle --release   # Play Store (.aab)
flutter build apk --release         # instal langsung (.apk)
```

- `applicationId` / namespace: `com.duitku.app`.
- Signing: `android/key.properties` + `android/app/upload-keystore.jks`
  (keduanya di-`.gitignore`, **jangan di-commit**). Tanpa file tersebut,
  build fallback ke debug key agar `run --release` tetap jalan lokal.
- Permission `INTERNET` sudah ada di manifest utama (dibutuhkan sync).
- Backup file `.jks` baik-baik — hilang berarti tidak bisa update app lagi.

## Regenerasi aset

```bash
dart run flutter_launcher_icons
dart run flutter_native_splash:create
```

Ganti file placeholder di `assets/icon/app_icon.png` /
`assets/splash/splash_logo.png` lalu jalankan ulang perintah di atas.

## Catatan penting

- Mengganti `applicationId` membuat Android menganggapnya aplikasi berbeda
  dengan database kosong — data lama tetap ada di paket lama.
  Jangan uninstall paket lama sebelum datanya dipindah / ter-sync.
- Release dan debug memakai signature berbeda — pindah antar keduanya
  memaksa uninstall dan menghapus data lokal (riwayat aman di Sheet).
- `flutter_native_splash` & `flutter_launcher_icons` ada di
  `dev_dependencies` agar tidak ikut ke APK.
- `android/gradle.properties` memakai `kotlin.incremental=false` sebagai
  workaround cache Kotlin korup (`Storage ... is already registered`).

Kalau **Finance Tracker**, stack-nya:

- **Flutter** — mobile app
- **Dart** — bahasa pemrograman
- **Riverpod** — state management
- **Isar** — local database
- **Google Apps Script** — backend/sync
- **Google Sheets** — penyimpanan/backup cloud
- **REST/HTTP** — komunikasi data dengan Apps Script
- **UUID** — identifikasi transaksi & anti-duplicate sync
- **Git/GitHub** — version control
- **Android APK** — deployment/testing
