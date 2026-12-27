# CatatUang — Pencatat Keuangan Harian, Baca Nota, Hutang, Tabungan & Buku Keluarga Suami–Istri

Aplikasi pencatat keuangan berbasis **Flutter** (`com.catatuang.catatUang`) yang siap di-build ke **iOS (`.ipa`)** melalui **SHIPBRICK + GitHub Actions (`macos-15`)**, lengkap dengan **Baca Nota (Apple Vision OCR)** dan **1 Buku Keuangan Bersama Suami–Istri** yang tersinkronisasi real-time lewat **Google Cloud Firestore** & **Firebase Auth**.

## Fitur Utama
- **Baca Nota Otomatis (Apple Vision OCR — Gratis & Offline di iPhone)**:
  - Foto struk langsung lewat kamera iPhone, pilih dari galeri, atau tempel teks struk digital/QRIS.
  - Otomatis membaca **total belanja**, **nama toko/merchant**, **tanggal struk**, dan **menebak kategorinya** lalu mengisi form transaksi.
- **1 Buku Keuangan Bersama Suami–Istri (Google Cloud Firestore)**:
  - Pilih peran pencatat (**Suami** / **Istri** / **Pribadi**).
  - Login Google 1-klik, buat **Buku Keluarga**, lalu undang email Google pasangan agar transaksi, hutang, dan tabungan langsung tersinkronisasi antara 2 iPhone (lengkap dengan label badge `Suami` / `Istri`).
  - Dapat diakses juga lewat **Web Companion** di browser: https://catatuang-sync-764497569086.asia-southeast1.run.app
- **Transaksi Harian (IDR) & Grafik**: Filter Harian/Bulanan/Semua, Grafik Donut per kategori, dan Grafik Batang 7 hari terakhir.
- **Hutang & Piutang**: Pisahkan Hutang Saya vs Piutang, pantau jatuh tempo, cicilan sebagian/lunas, serta catat otomatis ke transaksi harian.
- **Target Tabungan / Celengan**: Progress bar tiap target plus tombol cepat **Setor** & **Tarik**.

---

## Cara Install Gratis ke iPhone (Sideload `.ipa` via GitHub Actions)

1. Push repositori ini ke GitHub branch `main` (disarankan **Public** agar menit runner `macos-15` gratis tanpa batas).
2. Buka tab **Actions** → workflow **`ShipBrick Release (CatatUang iOS)`** otomatis berjalan di `macos-15`.
3. Unduh artifact **`CatatUang-iOS-Sideload-IPA`** berisi file `.ipa`.
4. Install ke iPhone pakai **Sideloadly**, **AltStore**, atau **SideStore** (dengan Apple ID gratis).
5. Di iPhone: **Settings → General → VPN & Device Management → Trust** Apple ID kamu.

---

## Cara Publish ke TestFlight / App Store via SHIPBRICK

Jika sudah memiliki akun **Apple Developer Program (\$99/tahun)**:
1. Hubungkan repo GitHub ini ke dashboard **SHIPBRICK** (`/integrations`).
2. Unggah sertifikat iOS (`.p12`, `.mobileprovision`, App Store Connect API Key `.p8`) di **Signing Vault** atau GitHub Secrets (`APPLE_TEAM_ID`, `IOS_PROFILE_NAME`, `IOS_CERT_P12_BASE64`, `IOS_CERT_PASSWORD`, `IOS_PROVISION_PROFILE_BASE64`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8_BASE64`).
3. Jalankan workflow dengan `distribution_mode: testflight_or_appstore`.
