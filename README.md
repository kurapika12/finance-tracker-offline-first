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
- **Analisa** — ringkasan otomatis lokal (bukan AI eksternal): rasio tabungan
  + status Sehat/Cukup/Perlu perhatian, statistik bulan ini, rata-rata harian,
  pengeluaran terbesar, bar kategori teratas, tren vs bulan lalu,
  dan kartu saran otomatis.
- **Profil** — nama panggilan persisten (SharedPreferences), jumlah transaksi,
  dan info "mencatat sejak".
- **Sync andal** — satu pintu sync per UUID (in-flight set) sehingga tidak ada
  POST ganda, auto-retry saat startup & koneksi pulih, `updatedAt` tidak
  tertimpa oleh update status sync. Sisi server (Apps Script) memakai
  `LockService` + upsert by UUID agar idempoten.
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
    insight/                     # halaman Analisa (ringkasan lokal)
    profile/                     # nama user persisten + halaman Profil
```

- State management: **Riverpod** (`Provider`, `FutureProvider`,
  `StateProvider`, `AsyncNotifierProvider`).
- Database lokal: **Isar** (`TransactionModel`, UUID sebagai key logis,
  `isarId` auto-increment internal, status `pending/synced/failed`).
- Sync: `POST` JSON ke Apps Script Web App
  (`lib/features/transaction/data/services/sync_service_provider.dart`).
  Timeout 15 dtk, sukses jika HTTP 200/302.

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

Analisis statis:

```bash
flutter analyze
```

## Konfigurasi sync (Google Sheets)

1. Buat Sheet dengan tab `Sheet1` dan Apps Script `doPost` yang upsert by
   UUID (pakai `LockService`, lihat riwayat pengembangan).
2. Deploy sebagai Web App → salin URL `/exec`.
3. Tempel ke `kGoogleAppsScriptUrl` di
   `lib/features/transaction/data/services/sync_service_provider.dart`.
4. **Deploy ulang → New version** setiap mengubah kode Apps Script,
   kalau tidak URL lama yang tetap jalan.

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

* **Flutter** — mobile app
* **Dart** — bahasa pemrograman
* **Riverpod** — state management
* **Isar** — local database
* **Google Apps Script** — backend/sync
* **Google Sheets** — penyimpanan/backup cloud
* **REST/HTTP** — komunikasi data dengan Apps Script
* **UUID** — identifikasi transaksi & anti-duplicate sync
* **Git/GitHub** — version control
* **Android APK** — deployment/testing


Beberapa **state management Flutter** yang umum:

* **setState** — bawaan Flutter, untuk state sederhana.
* **Provider** — sederhana dan cukup populer.
* **Riverpod** — pengembangan dari konsep Provider, lebih modern dan fleksibel.
* **Bloc / Cubit** — cocok untuk aplikasi yang lebih kompleks dan terstruktur.
* **GetX** — state management sekaligus routing dan dependency injection.
* **MobX** — reactive state management.
