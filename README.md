# CatatUang — Pencatat Keuangan Harian, Hutang & Tabungan (iOS / Flutter + SHIPBRICK)

Aplikasi pencatat keuangan harian berbasis **Flutter** (`com.catatuang.catatUang`) yang dirancang untuk di-build menjadi file **`.ipa` iOS** melalui **SHIPBRICK** dan **GitHub Actions (`macos-15`)**.

## Fitur Utama
- **Transaksi Harian (IDR)**: Catat pemasukan & pengeluaran dengan kategori lengkap, nominal cepat (`10 rb` – `250 rb`), tanggal, dan catatan.
- **Ringkasan Saldo & Filter**: Total saldo bersih, filter **Harian / Bulanan / Semua**, filter masuk/keluar, dan pengelompokan transaksi per hari.
- **Statistik & Grafik**: Grafik Donut pengeluaran per kategori + Grafik Batang arus kas 7 hari terakhir + rasio hemat.
- **Catatan Hutang & Piutang**: Pisahkan *Hutang Saya* dan *Piutang*, pantau tanggal jatuh tempo, bayar cicilan sebagian atau lunasi sekaligus (opsional otomatis tercatat ke transaksi harian).
- **Target Tabungan / Celengan**: Buat banyak target tabungan dengan ikon, progress bar, serta tombol cepat **Setor** & **Tarik**.
- **100% Offline di iPhone**: Data tersimpan lokal dan permanen menggunakan `SharedPreferences` (`NSUserDefaults` iOS).

---

## Jalur 1 — Install Gratis ke iPhone (Sideload `.ipa` via GitHub Actions)

Tidak perlu Mac dan tidak perlu akun Apple Developer berbayar (\$99/tahun):

1. **Buat repositori baru di GitHub** (publik gratis menit `macos-15` runner, atau private menggunakan kuota bulanan GitHub Actions) lalu push folder `catat_uang` ke branch `main`.
2. Buka tab **Actions** di repositori GitHub → workflow **`ShipBrick Release (CatatUang iOS)`** akan otomatis berjalan di runner `macos-15`.
3. Setelah selesai (sekitar 5–8 menit), klik run tersebut lalu unduh artifact **`CatatUang-iOS-Sideload-IPA`** (berisi file `CatatUang-v1.0.0+...-unsigned.ipa`).
4. Install `.ipa` ke iPhone menggunakan salah satu tool gratis berikut:
   - **Sideloadly** (Windows/macOS) — hubungkan iPhone via kabel USB, drag-and-drop file `.ipa`, masuk dengan Apple ID gratis, lalu klik **Start**.
   - **AltStore** atau **SideStore** — kirim `.ipa` ke iPhone lalu buka di AltStore/SideStore.
5. Di iPhone, buka **Settings → General → VPN & Device Management**, pilih Apple ID kamu, lalu tap **Trust**. *(Catatan: akun Apple ID gratis perlu refresh aplikasi tiap 7 hari; SideStore bisa refresh langsung di iPhone tanpa PC).*

---

## Jalur 2 — Publish ke TestFlight / App Store via SHIPBRICK

Jika sudah memiliki akun **Apple Developer Program (\$99/tahun)**:

1. Jalankan **SHIPBRICK** (`http://localhost:3000`) lalu sambungkan akun GitHub di `/integrations`.
2. Di Control Center SHIPBRICK, klik **Tambah Project** → pilih folder `catat_uang` (SHIPBRICK otomatis mendeteksi `pubspec.yaml`, `.fvmrc`, dan `PRODUCT_BUNDLE_IDENTIFIER = com.catatuang.catatUang`).
3. Unggah kredensial iOS di **Signing Vault** SHIPBRICK (`.p12`, `.mobileprovision`, App Store Connect API Key `.p8`) atau tambahkan sebagai **GitHub Actions Secrets** berikut di repo GitHub:
   - `APPLE_TEAM_ID`
   - `IOS_PROFILE_NAME`
   - `IOS_CERT_P12_BASE64`
   - `IOS_CERT_PASSWORD`
   - `IOS_PROVISION_PROFILE_BASE64`
   - `ASC_KEY_ID`
   - `ASC_ISSUER_ID`
   - `ASC_KEY_P8_BASE64`
4. Jalankan workflow **ShipBrick Release (CatatUang iOS)** dengan pilihan `distribution_mode: testflight_or_appstore`.
