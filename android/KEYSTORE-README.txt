CATATAN KEUANGAN - SIGNING ANDROID

Keystore : android/app/catatan-keuangan-release.jks
Alias    : catatan-keuangan
Password : lihat android/key.properties
Sertifikat SHA-256:
8B6B1363E9241F5184D3F2335C82394C69486AC5803C142C05A85FA496C9F2F8

BUILD RILIS YANG DIBAGIKAN

  flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64

Hasil:
  build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
  build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk

Catatan versionCode split APK:
  arm64  = 2000 + versionCode pubspec
  armv7  = 1000 + versionCode pubspec

Jangan mencampur APK split dengan APK universal. Kalau pengguna sudah
memasang APK split, update berikutnya harus APK split dengan versionCode
lebih tinggi (naikkan version di pubspec.yaml lalu build ulang).

Jangan hapus atau ganti keystore ini. Update APK berikutnya harus
ditandatangani dengan keystore yang sama agar bisa dipasang sebagai
update, bukan aplikasi baru.

Simpan salinan keystore dan key.properties di tempat aman. Jika file
ini hilang, aplikasi yang sudah terpasang tidak bisa di-update dengan
tanda tangan yang sama.
