# Kantin Cerdas v2.0.0 — Realtime & Push Notification Finalization (Backend + Firebase Android Client)

**Status:** QC-007 adalah fitur wajib dan P1 release blocker. Implementasi dan verifikasi lokal tersedia. Penerimaan FCM hosted dan dua Android fisik masih diperlukan.

## 1. Alur yang ditinjau

- `firebase_core` 5.2.0 dan `firebase_messaging` 17.1.0 dipasang. Gradle memakai Google Services 4.4.4 saat `KC_FCM_ENABLED=true`. Build default memakai fallback dan konfigurasi opt-in harus sesuai package APK. Permission Android dan binding lokal hanya dimulai setelah Shelf melaporkan FCM aktif serta terkonfigurasi.
- Shelf memvalidasi sesi dan role sebelum registrasi UUID instalasi QC-008. Migrasi forward-only `20261130000001_fcm_session_bindings.sql` memperkenalkan binding registrasi sesi serta fence untuk tumpang tindih POST/DELETE. Binding dan token yang diklaim diverifikasi sebelum worker mengirim. Hasil token kedaluwarsa tidak mencabut registrasi pengganti.
- Transport mengirim data-only dengan ID event, ID pesanan opak, tipe event, role, binding, serta masa berlaku 120 detik. Android menolak envelope auto-display dan memakai channel `kantin_order_updates` dengan copy generik. Foreground dan latar berbagi deduplikasi lokal. Tap native memakai handle sekali pakai. Aplikasi memeriksa sesi, binding, role dan hak baca pesanan lewat Shelf sebelum memperbarui UI atau membuka detail.
- Logout dan perubahan scope membersihkan notifikasi lokal serta mencabut registrasi yang sesuai. Pesan yang sudah diterima provider tidak dapat ditarik kembali. Untuk sesi yang baru dicabut dari perangkat lain, sebuah alert generik dapat tiba dalam masa berlaku provider bila Android belum mengetahui pencabutan. Akses detail tetap diperiksa server.
- SSE dan REST tetap tersedia ketika Firebase, izin atau jaringan tidak siap. Admin, Selesai, dan Gagal Diambil tetap dikecualikan dari push. Force-stop Android melalui Settings dapat menahan delivery sampai pengguna membuka aplikasi kembali. [Lifecycle FCM Android](https://firebase.google.com/docs/cloud-messaging/flutter/receive-messages)

## 2. Matriks Event `ORDER-017A`

| Event Outbox | Transisi Status | Penerima Push | Realtime Signal? | Push FCM? |
|---|---|---|---|---|
| `order_created` | `null -> menunggu_konfirmasi` | Owner | Ya | **Ya** |
| `order_cancelled` | `menunggu_konfirmasi -> dibatalkan` | Owner | Ya | **Ya** |
| `order_accepted` | `menunggu_konfirmasi -> diproses` | Customer | Ya | **Ya** |
| `order_rejected` | `menunggu_konfirmasi -> ditolak` | Customer | Ya | **Ya** |
| `order_ready` | `diproses -> siap_diambil` | Customer | Ya | **Ya** |
| `order_failed_fulfill` | `diproses -> gagal_dipenuhi` | Customer | Ya | **Ya** |
| `order_not_picked_up` | `siap_diambil -> tidak_diambil` | Customer | Ya | **Ya** |
| *(tidak ada)* | `siap_diambil -> selesai` | *(tidak ada)* | **Ya** | **Tidak** |
| *(tidak ada)* | `siap_diambil -> gagal_diambil` | *(tidak ada)* | **Ya** | **Tidak** |
| *(tidak ada)* | Seluruh aktivitas Admin | *(tidak ada)* | **Tidak** | **Tidak** |

---

## 3. Panduan Konfigurasi Manual (Nama Variabel & Lokasi File Saja — Tanpa Nilai Rahasia)

### A. Lokasi File Konfigurasi Android (Dikelola Manual Pemilik Proyek)
- Letakkan konfigurasi klien Firebase QA yang sesuai dengan package APK di `app/android/app/src/debug/google-services.json` untuk build debug, atau pada source set build yang akan diuji. Build dengan `--dart-define=KC_FCM_ENABLED=true` dan URL Shelf QA. Simpan file tersebut di luar Git.
- Ikuti runbook signing Android. Daftarkan package yang benar untuk APK QA dan pertahankan scope kredensial pemisah QA. Uji R1/R2 pada dua Android fisik sebelum meminta aktivasi hosted.


### B. Variabel Lingkungan Backend (Railway / Server)
| Nama Variabel | Nilai Default | Keterangan |
|---|---|---|
| `FCM_ENABLED` | `false` | Opt-in pada QA setelah migrasi, client dan identitas pengirim disetujui |
| `FCM_PROJECT_ID` | *(kosong)* | Firebase Project ID |
| `FCM_CLIENT_EMAIL` | *(kosong)* | `client_email` dari Firebase Service Account |
| `FCM_PRIVATE_KEY` | *(kosong)* | `private_key` PKCS#8 dari Firebase Service Account |
| `FCM_TOKEN_URI` | `https://oauth2.googleapis.com/token` | Endpoint OAuth2 Google |
| `FCM_API_BASE_URL` | `https://fcm.googleapis.com` | Base URL FCM HTTP v1 |
| `FCM_REQUEST_TIMEOUT_SECONDS` | `10` | Timeout per request FCM HTTP v1 |
| `FCM_MAX_RETRY_ATTEMPTS` | `5` | Batas percobaan ulang error sementara |
| `FCM_WORKER_ENABLED` | `false` | Aktifkan retry sweep di QA setelah prasyarat pengirim dan (R1/R2) terjadwal |
| `FCM_WORKER_POLL_INTERVAL_SECONDS` | `3` | Interval dasar worker |
| `REALTIME_SUPABASE_BROADCAST_ENABLED` | `false` | Ubah ke `true` jika mengaktifkan broadcast Supabase Realtime hosted |
| `REALTIME_SIGNAL_POLL_INTERVAL_MS` | `500` | Interval broker SSE saat ada subscriber aktif |
| `REALTIME_STREAM_HEARTBEAT_SECONDS` | `15` | Interval heartbeat `: ping` SSE |
| `REALTIME_SESSION_RECHECK_SECONDS` | `5` | Interval revalidasi sesi & deteksi rotasi topik (`R2`) |

## 4. Keputusan autentikasi pengirim

Shelf memakai OAuth 2.0 access token jangka pendek untuk FCM HTTP v1. Implementasi sekarang menukar assertion service account bertanda tangan untuk token yang di-cache. Di Railway, gunakan jalur ini hanya apabila kebijakan efektif organisasi mengizinkan kredensial service account dan pemilik menyetujui penggunaan serta rotasinya. Simpan pada konfigurasi rahasia backend, dengan hak mengirim FCM saja. Jangan gunakan credential tersebut untuk aplikasi Android. [Otorisasi FCM HTTP v1](https://firebase.google.com/docs/cloud-messaging/send/v1-api)

Jika `iam.disableServiceAccountKeyCreation` tetap berlaku, opsi keyless yang direkomendasikan adalah pengirim pada runtime Google dengan service account terpasang dan ADC. Opsi itu memerlukan keputusan hosting dan billing terpisah serta integrasi credential provider. Railway tidak menyediakan workload OIDC token untuk layanan yang berjalan menurut dokumentasi dukungannya. WIF langsung hanya layak bila tersedia penerbit identitas workload tepercaya dan berumur pendek. Identitas CI tidak dapat mewakili proses Railway yang berjalan terus. [Railway workload identity](https://station.railway.com/questions/does-railway-provide-workload-oidc-token-67d87e3d) · [Google ADC dan kredensial](https://cloud.google.com/iam/docs/service-account-creds)
