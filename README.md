# Catatan Keuangan

Aplikasi catatan keuangan pribadi untuk Android, dibuat dengan Flutter.
Semua data tersimpan lokal di HP: tanpa akun, tanpa cloud, dan tanpa izin
internet.

**Versi:** 0.2.0+2  
**Package:** `id.catatan.keuangan`  
**Android:** 7.0+ (minSdk 24, targetSdk 36)

## Fitur

- **Beranda** dengan kartu per dompet dan arus bulan berjalan.
- **Multi-dompet**: tambah, ubah, hapus, dan lihat saldo tiap dompet.
- **Transaksi** pemasukan/pengeluaran dengan kategori, tanggal, catatan,
  pencarian, dan filter riwayat.
- **Transfer antar dompet** lewat dua transaksi bertaut; kategori `Transfer`
  tidak dihitung sebagai pemasukan/pengeluaran.
- **Anggaran** per kategori per bulan, termasuk salin anggaran bulan lalu.
- **Tagihan** dengan jatuh tempo, tandai lunas, dan pengingat H-1 serta
  hari-H pukul 09.00.
- **Rencana** target masa depan dengan pengingat.
- **Transaksi berulang** bulanan (gaji, kos, langganan, cicilan).
- **Kategori custom** untuk pengeluaran dan pemasukan.
- **Laporan PDF** mingguan, bulanan, triwulan, dan tahunan.
- **Backup/restore penuh JSON** dan export/import CSV transaksi.
- **Kunci aplikasi** PIN 4–6 digit, opsional biometrik, auto-lock setelah
  1 menit di latar belakang.
- **Offline**: data tidak dikirim ke mana pun.

## Teknologi

| Bagian | Teknologi |
|---|---|
| Framework | Flutter 3.44.8 / Dart 3.12.2 |
| Database | `sqflite` (SQLite), versi skema 9 |
| Notifikasi | `flutter_local_notifications` 22.3.2, `timezone`, `flutter_timezone` |
| Keamanan | `local_auth`, `flutter_secure_storage`, `crypto` |
| File & laporan | `share_plus`, `file_picker`, `path_provider`, `pdf` |
| Format | `intl` |

## Requirement

- Flutter SDK 3.44+ (Dart 3.12+)
- JDK 17
- Android SDK dengan build-tools yang sesuai
- HP/emulator Android 7.0+
- Untuk build iOS: macOS + Xcode (belum diverifikasi di mesin Windows ini)

## Menjalankan

```bash
flutter pub get
flutter run
```

Untuk menjalankan versi rilis di perangkat:

```bash
flutter run --release
```

## Test dan analisis

```bash
flutter analyze
flutter test
```

Saat ini terdapat 52 test yang mencakup migrasi database, transfer,
transaksi berulang, anggaran, tagihan, backup/restore, dan dialog PIN.

## Build APK

Build dua APK kecil sesuai arsitektur CPU:

```bash
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64
```

Hasil:

- `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` — HP modern
- `build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk` — HP lama

APK universal (cadangan, ukuran lebih besar):

```bash
flutter build apk --release
```

### Catatan versionCode

Flutter memberi offset versionCode pada build split:

- arm64: `2000 + versionCode pubspec`
- armv7: `1000 + versionCode pubspec`

Contoh versi `0.2.0+2` menghasilkan versionCode **2002** (arm64) dan
**1002** (armv7). Update berikutnya harus memakai build split dengan
versionCode lebih tinggi. APK universal tidak bisa menimpa APK split karena
versionCode-nya lebih rendah.

## Signing

File yang dipakai:

- `android/key.properties` — password dan alias (tidak di-commit)
- `android/app/catatan-keuangan-release.jks` — keystore rilis
- Alias: `catatan-keuangan`

Jika `android/key.properties` tidak ada, build rilis akan memakai debug key.
Jangan membagikan APK hasil build tanpa keystore rilis.

Detail dan fingerprint sertifikat ada di `android/KEYSTORE-README.txt`.
Jangan menghapus keystore atau menggantinya, karena APK update harus
ditandatangani dengan kunci yang sama.

## Struktur proyek

```text
lib/
  core/
    app_lock.dart          # PIN, biometrik, layar kunci
    format.dart            # format rupiah, tanggal, periode
    notifications.dart     # jadwal pengingat tagihan/rencana
    refresh_bus.dart       # sinkronisasi antar tab
    theme/app_theme.dart   # warna, spacing, tipografi
  data/
    db/app_database.dart   # skema SQLite dan migrasi (v9)
    models/                # wallet, transaksi, tagihan, rencana, recurring
    repositories/          # operasi data dan statistik
    csv_backup.dart        # export/import CSV transaksi
    full_backup.dart       # backup/restore penuh JSON
    report.dart            # perhitungan laporan
    report_pdf.dart        # generator PDF
  ui/
    shell/                 # navigasi lima tab
    home/                  # Beranda dan catatan per dompet
    wallets/               # Kelola dompet
    budgets/               # Anggaran
    bills/                 # Tagihan
    plans/                 # Rencana
    recurring/             # Transaksi berulang
    settings/              # Pengaturan, kategori, backup
    transfer/              # Transfer antar dompet
    history/               # Riwayat dan pencarian
    widgets/               # komponen bersama
test/                      # unit dan regresi test
android/                   # konfigurasi Android dan signing
dist/                      # APK siap dibagikan + panduan pengguna
```

## Data dan backup

- Database SQLite lokal, skema versi 9.
- **Backup lengkap (JSON)** mencakup transaksi, dompet, tagihan, rencana,
  anggaran, jadwal berulang, dan kategori custom.
- **Restore** mengganti seluruh data yang ada. Backup dulu sebelum restore.
- **CSV** hanya berisi transaksi; import CSV menambahkan data dan melewati
  duplikat.
- **PIN aplikasi tidak ikut backup** karena disimpan di secure storage
  perangkat.

Panduan untuk pengguna akhir ada di `dist/CARA-INSTAL.md`.

## Distribusi

File siap dibagikan ada di `dist/`:

- `Catatan-Keuangan-v0.2.0-arm64.apk` (± 9,5 MB)
- `Catatan-Keuangan-v0.2.0-armv7.apk` (± 9,2 MB)
- versi `.zip` untuk cadangan pengiriman via WhatsApp
- `cadangan/Catatan-Keuangan-v0.2.0-universal.apk` (± 56 MB, fallback)

Distribusi saat ini berupa APK sideload, bukan Play Store. Untuk Play Store
perlu akun developer, build App Bundle (AAB), dan kebijakan signing Play
App Signing.

## Troubleshooting

| Masalah | Penyebab / solusi |
|---|---|
| APK tidak terpasang | ABI tidak cocok. Coba arm64 atau armv7 satunya. |
| WhatsApp menolak APK | Kirim file ZIP, lalu ekstrak di HP penerima. |
| Play Protect memblokir | Detail lainnya → Tetap instal. Ini normal untuk sideload. |
| Notifikasi tidak muncul | Izinkan notifikasi, matikan optimasi baterai, lalu sinkronkan ulang dari Pengaturan. |
| Build rilis memakai debug key | `android/key.properties` tidak ditemukan. |
| `flutter analyze` aneh di PowerShell | Jika hasil akhirnya "No issues found!", pesan stderr PowerShell bisa diabaikan. |
| Data hilang setelah instal ulang | Restore file backup JSON. |

## Batasan

- Fokus saat ini Android. Build iOS memerlukan macOS/Xcode.
- Dark mode belum tersedia; tema masih memakai warna compile-time.
- Notifikasi memakai alarm inexact, jadi waktu bisa bergeser beberapa menit
  tergantung penghemat baterai Android.
- Biometrik bergantung pada dukungan dan pengaturan HP.
- Data tersimpan per perangkat; pindah data hanya lewat backup JSON.

## Lisensi

Proyek pribadi. Belum ada lisensi publik.
