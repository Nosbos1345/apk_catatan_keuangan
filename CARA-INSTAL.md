# Catatan Keuangan

Aplikasi catatan keuangan pribadi untuk Android. Semua data tersimpan di HP,
tanpa akun, tanpa cloud, dan bisa dipakai tanpa internet.

**Versi:** 0.2.0  
**Android:** 7.0 ke atas  
**Bahasa:** Indonesia

## Daftar isi

1. Pilih file yang sesuai
2. Cara instal
3. Saat pertama dibuka
4. Alur pemakaian
5. Backup dan restore
6. Kunci aplikasi
7. Notifikasi
8. Data dan privasi
9. Jika ada masalah
10. Update aplikasi

---

## 1. Pilih file yang sesuai

Ada dua versi APK:

| File | Ukuran | Cocok untuk |
|---|---:|---|
| `Catatan-Keuangan-v0.2.0-arm64.apk` | ± 9,5 MB | HP Android modern (2018 ke atas) |
| `Catatan-Keuangan-v0.2.0-armv7.apk` | ± 9,2 MB | HP lama / 32-bit |

**Cara cepat:** coba yang **arm64** dulu. Kalau muncul pesan
**"Aplikasi tidak terpasang"** atau **"tidak kompatibel"**, coba yang **armv7**.

Kalau WhatsApp menolak file APK, gunakan file ZIP yang sudah disiapkan:

- `Catatan-Keuangan-v0.2.0-arm64.zip`
- `Catatan-Keuangan-v0.2.0-armv7.zip`

---

## 2. Cara instal

### Dari WhatsApp

1. Buka chat, ketuk file APK sampai terunduh.
2. Kalau yang dikirim ZIP, ekstrak dulu lewat aplikasi **Files** atau **ZArchiver**.
3. Ketuk file APK.
4. Muncul **"Instal aplikasi tidak dikenal"** → pilih **Pengaturan** →
   izinkan **WhatsApp** (atau **Files**) → kembali.
5. Ketuk **Instal**.
6. Kalau Play Protect muncul, pilih **Detail lainnya** → **Tetap instal**.
7. Buka aplikasi.

### Dari Google Drive

1. Buka link Drive yang dibagikan.
2. Unduh APK.
3. Buka file dari notifikasi atau aplikasi **Files**.
4. Ikuti langkah izin instalasi seperti di atas.

### Kalau muncul peringatan

- **"Blocked by Play Protect"** → **Detail lainnya** → **Tetap instal**.
- **"Aplikasi tidak terpasang"** → coba APK satunya (arm64/armv7).
- **"Tidak cukup ruang"** → kosongkan sedikit ruang, lalu coba lagi.

> Aplikasi ini tidak berasal dari Play Store. Peringatan tersebut normal
> untuk APK yang dibagikan langsung.

---

## 3. Saat pertama dibuka

1. **Izinkan notifikasi** saat diminta. Ini dipakai untuk pengingat tagihan
   dan rencana.
2. Di **Beranda** biasanya sudah ada dompet awal: Tunai, DANA, GoPay, OVO,
   dan ShopeePay.
3. Kalau ingin dompet lain, ketuk **+ Tambah dompet** di Beranda atau ikon
   **+** di tab **Kelola**.
4. Data awal kosong. Mulai dari mencatat transaksi pertama.

---

## 4. Alur pemakaian

### Alur singkat

Buka aplikasi → Beranda → ketuk dompet → tombol **Tambah** → isi nominal,
kategori, dan tanggal → **Simpan**.

### Beranda

- Menampilkan kartu setiap dompet dan arus bulan ini (masuk − keluar).
- Ketuk kartu dompet untuk membuka catatan dompet tersebut.
- Ikon **gear** di kanan atas membuka **Pengaturan**.

### Mencatat transaksi

1. Ketuk salah satu dompet di Beranda.
2. Ketuk tombol **Tambah** di kanan bawah.
3. Pilih **Keluar** (pengeluaran) atau **Masuk** (pemasukan).
4. Isi **Nominal**, pilih **Kategori**, atur **Tanggal**.
5. Tambahkan **Catatan** bila perlu.
6. Ketuk **Simpan**.

### Mengubah atau menghapus transaksi

- Ketuk transaksi untuk **mengubah**.
- Geser transaksi ke kiri untuk **menghapus**. Setelah dihapus, muncul
  tombol **Urungkan**.
- Transfer tidak bisa diubah satu sisi. Hapus transfer lalu buat yang baru.

### Melihat riwayat dan mencari

- Di layar dompet, ketuk **Riwayat transaksi** atau salah satu kartu ringkasan.
- Gunakan kolom pencarian untuk mencari catatan, kategori, dompet, atau nominal.
- Riwayat bisa difilter berdasarkan bulan dan tipe (pemasukan/pengeluaran).

### Transfer antar dompet

1. Buka menu tiga titik di layar dompet, atau
   **Pengaturan → Transfer antar dompet**.
2. Pilih **Dari dompet** dan **Ke dompet**.
3. Isi nominal, tanggal, dan catatan bila perlu.
4. Ketuk **Transfer**.

Transfer membuat dua catatan yang saling terhubung. Kategori **Transfer**
tidak dihitung sebagai pemasukan atau pengeluaran, jadi total tidak dobel.

### Anggaran

1. Buka tab **Anggaran**.
2. Ketuk kategori yang ingin diberi target.
3. Masukkan nominal, lalu **Simpan**.
4. Isi **0** atau kosongkan untuk menghapus target.
5. Ikon salin di kanan atas menyalin anggaran dari bulan sebelumnya.

### Tagihan

1. Buka tab **Tagihan**.
2. Ketuk **Tambah**.
3. Isi nama tagihan, nominal, jatuh tempo, dompet, dan catatan.
4. Simpan.
5. Saat sudah dibayar, buka menu tagihan → **Tandai lunas**.
6. Kalau salah, pilih **Batalkan lunas**.

Menandai lunas akan membuat transaksi **Tagihan** otomatis. Notifikasi
pengingat muncul H-1 dan pada hari jatuh tempo pukul 09.00.

### Rencana

1. Buka tab **Rencana**.
2. Ketuk ikon **+** di kanan atas atau **Buat rencana**.
3. Isi nama rencana, nominal, tanggal target, dan catatan.
4. Simpan.

Rencana dipakai untuk target masa depan, misalnya liburan atau beli barang.
Pengingat muncul H-1 dan pada tanggal target.

### Transaksi berulang

1. Buka **Pengaturan → Transaksi berulang**.
2. Ketuk **Jadwal**.
3. Pilih **Keluar/Masuk**, isi nama, nominal, kategori, dompet, dan tanggal
   tiap bulan.
4. Simpan.

Contoh: gaji tanggal 25, kos tanggal 1, langganan tanggal 10. Transaksi
dibuat otomatis saat jatuh tempo. Tanggal 29–31 otomatis menyesuaikan akhir
bulan jika bulannya lebih pendek.

### Kategori custom

1. Buka **Pengaturan → Kategori custom**.
2. Pilih **Pengeluaran** atau **Pemasukan**.
3. Ketuk ikon **+**, masukkan nama kategori.
4. Kategori baru langsung muncul di form transaksi.

Kategori bawaan tetap ada dan tidak bisa dihapus.

### Laporan PDF dan CSV

Di layar dompet, buka menu tiga titik:

- **Laporan PDF** → pilih Mingguan (tanggal 1–7), Bulanan, Triwulan, atau
  Tahunan.
- **Backup data (CSV)** → ekspor bulan ini, ekspor semua data, atau impor
  dari CSV.

CSV cocok untuk dibuka di Excel/Google Sheets. CSV hanya berisi transaksi,
bukan seluruh data aplikasi.

---

## 5. Backup dan restore

### Backup lengkap (JSON)

1. Buka **Pengaturan → Backup lengkap (JSON)**.
2. Pilih tujuan: simpan ke Files, Google Drive, WhatsApp, atau aplikasi lain.
3. File berisi semua data: transaksi, dompet, tagihan, rencana, anggaran,
   jadwal berulang, dan kategori custom.

### Restore

1. Buka **Pengaturan → Restore dari backup**.
2. Pilih file JSON.
3. Baca ringkasan, lalu ketuk **Restore**.
4. **Semua data yang ada sekarang akan diganti** dengan isi backup.

> Backup dulu sebelum restore. Restore tidak bisa dibatalkan.

### Pindah ke HP baru

1. Di HP lama: **Backup lengkap (JSON)** → simpan/kirim file.
2. Di HP baru: instal aplikasi → **Restore dari backup** → pilih file.
3. PIN aplikasi tidak ikut backup. Atur ulang PIN di HP baru.

### CSV

- CSV untuk export/import transaksi saja.
- Import CSV **menambahkan** transaksi dan melewati duplikat; data lama
  tidak dihapus.
- Untuk pindah HP atau backup penuh, gunakan **JSON**, bukan CSV.

---

## 6. Kunci aplikasi

1. Buka **Pengaturan → Kunci aplikasi**.
2. Masukkan PIN 4–6 digit, lalu ulangi.
3. Kalau HP mendukung, aktifkan **Buka dengan sidik jari**.
4. Aplikasi terkunci saat dibuka dan setelah 1 menit di latar belakang.
5. Salah PIN 5 kali → tunggu 30 detik.

**Penting:** Tidak ada tombol "lupa PIN". Kalau PIN lupa, data aplikasi
harus dihapus/diinstal ulang, lalu restore backup JSON. Karena itu, backup
rutin sebelum memakai kunci aplikasi.

PIN disimpan aman di HP dan **tidak ikut** file backup.

---

## 7. Notifikasi

- Saat pertama membuka aplikasi, izinkan notifikasi.
- Pengingat tagihan dan rencana: **H-1** dan **hari-H pukul 09.00**.
- Android bisa menggeser waktu notifikasi beberapa menit karena penghemat
  baterai.
- Kalau notifikasi tidak muncul:
  1. Buka **Pengaturan Android → Aplikasi → Catatan Keuangan → Notifikasi**
     dan pastikan diizinkan.
  2. Matikan optimasi baterai untuk aplikasi ini.
  3. Buka aplikasi, lalu buka
     **Pengaturan → Pengingat tagihan & rencana** untuk menyinkronkan ulang.

---

## 8. Data dan privasi

- Semua data tersimpan **offline di HP**.
- Tidak perlu akun, tidak ada sinkronisasi cloud.
- Aplikasi tidak meminta izin internet.
- Setiap HP punya data sendiri. Pindah data hanya lewat backup JSON.
- Menghapus aplikasi akan menghapus datanya. Backup dulu.

---

## 9. Jika ada masalah

| Masalah | Solusi |
|---|---|
| APK tidak terpasang | Coba versi arm64/armv7 satunya; pastikan ruang cukup |
| "Tidak kompatibel" | HP butuh versi ABI yang berbeda |
| WhatsApp menolak APK | Kirim file ZIP, lalu ekstrak |
| Play Protect memblokir | Detail lainnya → Tetap instal |
| Notifikasi tidak muncul | Izinkan notifikasi, matikan optimasi baterai, sinkronkan ulang |
| Lupa PIN | Hapus data/instal ulang, lalu restore backup JSON |
| Data hilang setelah instal ulang | Restore file backup JSON |
| PDF/CSV gagal dibagikan | Coba lagi, pastikan ada aplikasi Files/Drive |

---

## 10. Update aplikasi

- Instal APK baru **langsung di atas** aplikasi lama; data tetap tersimpan
  selama package dan tanda tangannya sama.
- Gunakan versi ABI yang sama (arm64 tetap arm64, armv7 tetap armv7).
- Jangan uninstall aplikasi lama sebelum update kalau belum punya backup.
- Kalau berpindah ABI, backup JSON dulu, lalu restore setelah instal ulang.

---

**Catatan Keuangan 0.2.0**  
Dibuat untuk pencatatan pribadi. Semoga membantu.
