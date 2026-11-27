# MILESTONES.md — Roadmap Implementasi Kantin Cerdas

Dokumen ini adalah peta kerja resmi bagi AI Agent (**Codex Astra**, **Antigravity / Agy**) untuk menyelesaikan implementasi aplikasi **Kantin Cerdas** secara terstruktur, bertahap, dan terverifikasi.

Semua agent **WAJIB** membaca `AGENTS.md` dan peran terkait di `.agent/workflows/` sebelum mengerjakan milestone mana pun.

---

## 0. Batas Isolasi Workspace (WAJIB)
- Fokus EKSKLUSIF pada file yang benar-benar ada di dalam workspace `kantin_cerdas_app/` saat ini.
- DILARANG membaca direktori di luar workspace (`../`) atau mengacu pada riwayat/snapshot proyek lama.
- Jika dokumen di `docs/` menyebut file Flutter lama yang tidak ada di `app/lib/` (misalnya `auth_view.dart`, `server_all.dart`, `com.example.kantin_cerdas`), anggap itu catatan historis; selalu verifikasi struktur aktual langsung dari `app/lib/`, `app/pubspec.lock`, dan `server/backend/`.

## Protokol Eksekusi Wajib (Anti-Halu)

1. **Kerjakan tepat 1 Milestone per sesi** sesuai urutan (`M1` → `M6`), kecuali pemilik proyek meminta spesifik.
2. **Patuhi pemisahan peran `.agent/workflows/`:**
   - Pekerjaan di `presentation/` dan `shared/widgets/` mengikuti `03_ui_agent.md` (100% `KcTheme`, 0 warna hex hardcoded, 0 HTTP/Supabase).
   - Pekerjaan di `core/`, `application/`, dan `data/` mengikuti `04_logic_agent.md` (100% sesuai kontrak aktual di `server/backend/lib/src/modules/`, jangan mengarang endpoint/DTO).
   - Sebelum menandai milestone selesai, jalankan self-audit `02_architect_enforcer_agent.md` dan verifikasi `05_qa_reviewer_agent.md`.
3. **Update Checkbox Jujur:** Ubah `[ ]` menjadi `[x]` **HANYA** setelah seluruh perintah verifikasi (`format`, `analyze`, `test`) benar-benar dijalankan dan lulus (`exit code 0`).
4. **Aturan Git:** Bekerja langsung di branch lokal `main`. Jangan melakukan `git push` atau operasi destruktif tanpa instruksi pemilik proyek.
5. **Batas Keras MVP (Dilarang Ditambahkan di Semua Milestone):**
   - Tidak ada delivery/ongkir, pembayaran digital, rating/ulasan, promo/diskon, varian/topping, stok numerik, unpublish kantin, hapus menu permanen, auto-timeout pesanan, grafik pendapatan/keuangan, pemilihan universitas di Beranda Customer, atau AI add-to-cart/auto-checkout.

---

## M0 — Fondasi & Baseline (SELESAI · TERKUNCI)

Status: `[x] SELESAI` *(Jangan bongkar atau duplikasi komponen di bawah ini)*

- [x] **Backend & Database (`server/`):** Modular monolith Dart Shelf (`server/backend/`, 331/331 `dart test` lulus) + 8 migrasi SQL (`server/supabase/migrations/20261118000001` s.d. `20261122000002`). Default `AI_PROVIDER_ENABLED=false` & `FCM_ENABLED=false`.
- [x] **Design System (`app/lib/theme/`):** 7 file `KcTheme` (`READ-ONLY`) + aset font `PlusJakartaSans` & logo resmi (`app_logo.png`, `google_logo.png`).
- [x] **Global Widgets Inti (`app/lib/shared/widgets/`):** `KcFormField`, `KcSearchField`, `KcPrimaryButton`, `KcEmptyState`, `KcLoadingState` + 12 widget tests lulus.
- [x] **UI Auth Awal (`app/lib/features/auth/presentation/`):**
  - `login_page.dart` (`UI-AUTH-001` — **FINAL · LOCKED**, dilarang ubah struktur/copy) + `google_sign_in_button.dart`.
  - `register_step1_page.dart` (`UI-AUTH-002A` — DRAFT) + `register_step2_page.dart` (`UI-AUTH-002B` — DRAFT) + `auth_step_header.dart`.

---

## M1 — Core, Global Widgets Lanjutan, & Modul Auth Lengkap

Status: `[x] SELESAI`
**Peran Aktif:** `03_ui_agent.md` → `04_logic_agent.md` → `02_architect_enforcer_agent.md` + `05_qa_reviewer_agent.md`
**Dokumen Wajib Dibaca:**
- `docs/ui/shared/05_KOMPONEN_BERSAMA.md`, `docs/ui/shared/06_STATES_LOADING_ERROR.md`
- `docs/ui/auth/05_VERIFIKASI_EMAIL_UI_AUTH_003.md`, `06_LUPA_PASSWORD_UI_AUTH_004A.md`, `07_RESET_PASSWORD_UI_AUTH_004C.md`, `08_STATE_NAVIGASI_PENGUJIAN.md`
- `docs/business/04_Authentication_Business_Specification_v1.0.md` & `AMENDEMEN_AUTH_005_005A_2026-11-20.md`
- Kontrak aktual backend: `server/backend/lib/src/modules/auth/`

Gunakan go_router (cek versi aktual di app/pubspec.lock) di app/lib/core/router/ dengan StatefulShellRoute untuk shell role dan redirect terpusat berbasis state sesi backend.

### Target Scope & Checklist
- [x] **Global Widgets Lanjutan (`app/lib/shared/widgets/`):**
  - `kc_status_text.dart`: label status bisnis resmi (teks selalu ada, warna via `KcStatusColors`/`ColorScheme`).
  - `kc_confirm_sheet.dart`: modal bottom sheet konfirmasi (judul, penjelasan, tombol Batal & Konfirmasi >= 48dp).
  - `kc_reason_sheet.dart`: modal bottom sheet wajib alasan (tombol konfirmasi **disabled** jika kosong/spasi).
  - `kc_checkout_action_bar.dart`: bar bawah aman SafeArea berisi total harga + 1 CTA utama.
- [x] **Global Utils (`app/lib/shared/utils/`):**
  - Formatter Rupiah bulat (`id-ID`, contoh `Rp15.000`, tanpa pembulatan float liar).
  - Formatter tanggal/waktu `Asia/Jakarta` (WIB).
- [x] **3 Layar UI Auth Tersisa (`app/lib/features/auth/presentation/pages/`, STATUS: DRAFT, tanpa OTP):**
  - `verify_email_page.dart` (`UI-AUTH-003`): tampilkan email aktual wrap aman, CTA "Saya sudah verifikasi" & "Kirim ulang email" (>= 48dp).
  - `forgot_password_page.dart` (`UI-AUTH-004A`): state terkirim wajib menampilkan kalimat netral (tidak membocorkan apakah email terdaftar).
  - `reset_password_page.dart` (`UI-AUTH-004C`): dukung 3 state (`valid`, `invalidLink` + "Minta tautan baru", `success` + "Masuk").
  - *Guard:* Jangan mengubah layout `login_page.dart` (`LOCKED`), `register_step1_page.dart`, atau `register_step2_page.dart`.
- [x] **Core & Integrasi Auth (`app/lib/core/` + `app/lib/features/auth/{data,application}/`):**
  - `core/config/`: baca `--dart-define` publik (`API_BASE_URL`, `SUPABASE_URL`, `AUTH_GOOGLE_ENABLED`, `AUTH_EMAIL_LINK_HOST`). Zero secrets.
  - `core/network/`: HTTP client bersama ke Shelf `/v1`, header `Authorization: Bearer`, penanganan error terstruktur & offline.
  - `auth/data/`: DTO & `AuthRepository` 100% cocok dengan route aktual `server/backend/lib/src/modules/auth/` (login, register 2 langkah + upload foto wajib, cek verifikasi email, forgot/reset password, Google OAuth PKCE).
  - `auth/application/`: Controller/Notifier (pakai state management yang sudah ada di `app/pubspec.yaml`), sambungkan ke seluruh layar Auth. Role & status aktif 100% dari backend.
- [x] **Test (`app/test/`):** Widget test 3 layar Auth baru + unit test formatter IDR/WIB, `AuthRepository`, dan Auth controller.

### Gerbang Verifikasi M1
- [x] `dart format --output=none --set-exit-if-changed lib test` (di `app/`)
- [x] `flutter analyze --no-pub --fatal-infos --fatal-warnings lib test` (di `app/`)
- [x] `flutter test --no-pub` (di `app/`)
- [x] Audit Architect: 0 warna hex hardcoded di luar `theme/`, 0 HTTP/Supabase di `presentation/`.

---

## M2 — Modul Customer Lengkap (Katalog, Keranjang, Checkout, Pesanan, Profil)

Status: `[ ] BELUM`
**Peran Aktif:** `03_ui_agent.md` → `04_logic_agent.md` → `02_architect_enforcer_agent.md` + `05_qa_reviewer_agent.md`
**Dokumen Wajib Dibaca:**
- `docs/ui/shared/04_NAVIGASI.md`, `docs/ui/shared/07_STATUS_PESANAN.md`, `docs/ui/shared/11_KOREKSI_DAN_OPEN_ISSUES.md`
- `docs/ui/customer/UI-CUSTOMER-001` s.d. `011`
- Kontrak aktual backend: `server/backend/lib/src/modules/catalog/` & `server/backend/lib/src/modules/customer/`

### Target Scope & Checklist
- [ ] **Shell Navigasi Customer (`app/lib/features/customer/presentation/`):**
  - `BottomAppBar` dengan `CircularNotchedRectangle` + `FloatingActionButtonLocation.centerDocked`, ikon `Icons.smart_toy_rounded` **tanpa teks visual**, wajib `semanticLabel: 'Food Assistant'`.
  - 4 tab seimbang: `Beranda`, `Cari`, `Pesanan`, `Profil`. FAB hanya di shell root, bukan di subhalaman.
- [ ] **2 Layar FINAL · LOCKED (patuhi persis):**
  - `customer_home_page.dart` (`UI-CUSTOMER-001`): header tunggal "Mau makan apa hari ini?" + ikon keranjang kanan atas; search "Cari makanan atau kantin..."; heading "Jelajahi Kantin" + filter Semua/Buka/Tutup; kartu horizontal ringkas; kantin Tutup tetap bisa dibuka. **Tanpa** pemilihan universitas, banner AI, rating, atau diskon.
  - `stall_detail_page.dart` (`UI-CUSTOMER-002`): pencarian menu hanya dalam kantin terpilih; bedakan jelas Kantin Tutup vs Owner nonaktif; menu Habis tombol tambah disabled; menu arsip tidak tampil.
- [ ] **9 Layar DRAFT (1 layar = 1 file di `presentation/pages/`):**
  - `menu_detail_page.dart` (`UI-CUSTOMER-003`): qty mulai 1, catatan per item opsional, konfirmasi ganti keranjang via `KcConfirmSheet` jika beda kantin.
  - `cart_page.dart` (`UI-CUSTOMER-004`): identitas 1 kantin di atas, catatan per item + field catatan umum pesanan terpisah (`ORDER-010`), item Habis/Diarsipkan/harga berubah tetap tampil dengan peringatan dan memblokir checkout (tanpa auto-delete).
  - `checkout_page.dart` (`UI-CUSTOMER-005`): read-only, "Ambil langsung di kantin", "Bayar tunai saat mengambil makanan", CTA "Kirim Pesanan" di `KcCheckoutActionBar`. Gunakan `Idempotency-Key` persisten/stabil; tangani harga berubah, offline (disabled), dan respons tidak pasti tanpa pesanan ganda.
  - `customer_order_detail_page.dart` (`UI-CUSTOMER-006`): timeline dari event backend, Barcode **Code 128** tampil **HANYA** saat `Siap Diambil`, kenali 6 status terminal termasuk **`Gagal Diambil`** (`ORDER-013B`: tampilkan alasan, `Belum Lunas`, tanpa barcode), tombol Batalkan hanya saat `Menunggu Konfirmasi`.
  - `customer_orders_page.dart` (`UI-CUSTOMER-007`): tab Pesanan Aktif & Riwayat.
  - `global_search_page.dart` (`UI-CUSTOMER-008`): 2 kelompok hasil terpisah (`Kantin` & `Menu`), abaikan respons stale saat query berubah.
  - `customer_profile_page.dart` (`UI-CUSTOMER-009`): identitas + status pengajuan Owner + tombol "Masuk Area Owner" bila role backend Owner + logout konfirmasi.
  - `owner_application_page.dart` (`UI-CUSTOMER-010`): identitas read-only + 3 field wajib (Nama rencana kantin, Lokasi rencana, Alasan singkat) + 3 status (Menunggu Review / Disetujui / Ditolak + alasan).
  - `edit_profile_settings_page.dart` (`UI-CUSTOMER-011`): edit nama/foto (konfirmasi ganti foto Google), email read-only, pengaturan tema (Terang/Gelap/Sistem).
- [ ] **Data & Application (`app/lib/features/customer/{data,application}/`):** Integrasi penuh ke `/v1/catalog/*` dan `/v1/customer/*`.
- [ ] **Test (`app/test/features/customer/`):** LOCKED check `001` & `002`, konfirmasi ganti kantin, barcode hanya saat `Siap Diambil`, `Gagal Diambil`, dan idempotensi checkout.

### Gerbang Verifikasi M2
- [ ] `dart format --output=none --set-exit-if-changed lib test`
- [ ] `flutter analyze --no-pub --fatal-infos --fatal-warnings lib test`
- [ ] `flutter test --no-pub`
- [ ] Audit Architect: 0 pelanggaran LOCKED, 0 warna hex hardcoded, 0 HTTP di `presentation/`.

---

## M3 — Modul Owner Lengkap (Dashboard, Kantin, Kategori, Menu, Pesanan, Scanner)

Status: `[ ] BELUM`
**Peran Aktif:** `03_ui_agent.md` → `04_logic_agent.md` → `02_architect_enforcer_agent.md` + `05_qa_reviewer_agent.md`
**Dokumen Wajib Dibaca:**
- `docs/ui/shared/07_STATUS_PESANAN.md`, `docs/ui/shared/11_KOREKSI_DAN_OPEN_ISSUES.md`
- `docs/ui/owner/UI-OWNER-001` s.d. `008`
- Kontrak aktual backend: `server/backend/lib/src/modules/owner/`

### Target Scope & Checklist
- [ ] **Shell Navigasi Owner:** 4 tab datar sejajar (`Beranda`, `Pesanan`, `Menu`, `Kantin`), **TANPA** notch dan **TANPA** FAB robot.
- [ ] **Seluruh Layar Owner (DRAFT, 1 layar = 1 file di `app/lib/features/owner/presentation/pages/`):**
  - `owner_home_page.dart` (`UI-OWNER-001`): empty state Owner baru, info draft belum terbit, status terbit + tombol manual Buka/Tutup + deret angka aktif (`Menunggu Konfirmasi`/`Diproses`/`Siap Diambil`) + "Perlu Ditangani". **Tanpa** grafik pendapatan/keuangan.
  - `owner_stall_profile_page.dart` (`UI-OWNER-002`): 3 field wajib (**Nama Kantin**, **Kampus/Universitas** `OWNER-001`, **Lokasi fisik detail**) + jadwal informatif (collapsible) + estimasi persiapan umum; tombol **Terbitkan Kantin** hanya jika syarat backend terpenuhi (profil lengkap + minimal 1 menu Tersedia, `OWNER-002`), konfirmasi tanpa Unpublish, mulai dalam status Tutup.
  - `owner_categories_page.dart` (`UI-OWNER-003`): daftar + divider, bottom sheet tambah/ubah; **Hapus** kategori hanya jika kosong dari menu aktif maupun arsip (`OWNER-004A`).
  - `owner_menu_list_page.dart` + `owner_menu_form_page.dart` (`UI-OWNER-004`): tab Menu Aktif / Arsip; FAB bulat `+` kanan bawah **HANYA** di daftar Menu Aktif; form di halaman terpisah; toggle Tersedia/Habis, **Arsipkan**, dan **Pulihkan** (`OWNER-005`). Tanpa hapus permanen/topping/stok numerik.
  - `owner_orders_page.dart` (`UI-OWNER-005`): tab Aktif / Riwayat, baris bersih tanpa tombol aksi berdesakan + pintasan Cari/Scan.
  - `owner_order_detail_page.dart` (`UI-OWNER-006`): snapshot read-only + 1 CTA utama + aksi alternatif sah per status:
    - `Menunggu Konfirmasi` → Terima (`Diproses`) / Tolak (`Ditolak`, wajib `KcReasonSheet`).
    - `Diproses` → Tandai Siap (`Siap Diambil`) / `Gagal Dipenuhi` (wajib `KcReasonSheet`).
    - `Siap Diambil` → Selesaikan + Tunai Diterima (`Selesai` + `Lunas` atomik, wajib `KcConfirmSheet`) / `Tidak Diambil` / **`Gagal Diambil`** (`ORDER-013B`, wajib `KcReasonSheet` + konfirmasi, tetap `Belum Lunas`).
    - Terminal → read-only tanpa tombol mutasi.
  - `owner_order_scan_page.dart` (`UI-OWNER-007`): pindai Code 128 (pertahankan leading zero sebagai string) + fallback input manual jika izin kamera ditolak. **Lookup-only** (buka `UI-OWNER-006`, dilarang auto-complete).
  - `owner_account_page.dart` (`UI-OWNER-008`): identitas + CTA **Beralih ke Customer** (tanpa ubah role DB) + logout konfirmasi.
- [ ] **Data & Application (`app/lib/features/owner/{data,application}/`):** Integrasi penuh ke `/v1/owner/*`.
- [ ] **Test (`app/test/features/owner/`):** Field kampus, hapus kategori kosong vs berisi arsip, pulihkan arsip, transisi `Gagal Diambil`, dan scan lookup-only.

### Gerbang Verifikasi M3
- [ ] `dart format --output=none --set-exit-if-changed lib test`
- [ ] `flutter analyze --no-pub --fatal-infos --fatal-warnings lib test`
- [ ] `flutter test --no-pub`
- [ ] Audit Architect: 0 fitur terlarang, 0 warna hex hardcoded, 0 HTTP di `presentation/`.

---

## M4 — Modul Admin Lengkap (Dashboard, Pengajuan, Pengguna, Kantin Read-Only)

Status: `[ ] BELUM`
**Peran Aktif:** `03_ui_agent.md` → `04_logic_agent.md` → `02_architect_enforcer_agent.md` + `05_qa_reviewer_agent.md`
**Dokumen Wajib Dibaca:**
- `docs/ui/admin/UI-ADMIN-001` s.d. `005`
- `docs/business/05_Admin_Business_Specification_v1.0.md`
- Kontrak aktual backend: `server/backend/lib/src/modules/admin/`

### Target Scope & Checklist
- [ ] **Shell Navigasi Admin:** 4 tab datar sama rata (`Beranda`, `Pengajuan`, `Pengguna`, `Kantin`), **TANPA** FAB.
- [ ] **Seluruh Layar Admin (DRAFT, 1 layar = 1 file di `app/lib/features/admin/presentation/pages/`):**
  - `admin_home_page.dart` (`UI-ADMIN-001`): 4 ringkasan administratif (`Pengguna`, `Pengajuan Owner`, `Kantin`, `Akun Nonaktif`) + fokus Pengajuan Menunggu Review. Jangan tampilkan angka `0` palsu saat error. **Tanpa** statistik transaksi/keuangan.
  - `admin_applications_page.dart` + `admin_application_detail_page.dart` (`UI-ADMIN-002`): tab Menunggu/Riwayat; detail menampilkan **Indikator Pesanan Aktif: Ada / Tidak Ada** read-only dari backend (tanpa detail transaksi); Setujui via `KcConfirmSheet`; Tolak wajib via `KcReasonSheet`.
  - `admin_users_page.dart` + `admin_user_detail_page.dart` (`UI-ADMIN-003`): Nonaktifkan akun wajib `KcReasonSheet`; **Aktifkan Kembali / Reaktivasi** via `KcConfirmSheet` (`ADMIN-003`); tampilkan error guard backend (anti self-deactivation, anti last-admin, pesanan aktif).
  - `admin_stalls_page.dart` + `admin_stall_detail_page.dart` (`UI-ADMIN-004`): **100% READ-ONLY** ("Hanya dapat dilihat oleh Admin"), tanpa tombol edit/buka/tutup/transaksi.
  - `admin_account_page.dart` (`UI-ADMIN-005`): identitas, tema, logout konfirmasi (tanpa tombol ubah role).
- [ ] **Data & Application + Anti-Regresi M2 (`app/lib/features/admin/{data,application}/`):**
  - Integrasi penuh ke `/v1/admin/*`.
  - **WAJIB (Anti-Regresi Riverpod M2):** Controller mutasi Admin **DILARANG** membaca derived provider yang me-watch dirinya sendiri (cegah `CircularDependencyError`). Satu konfirmasi sah = tepat 1 mutasi ke repository.
- [ ] **Test (`app/test/features/admin/`):** Uji M2 (approve/reject/deactivate/reactivate mencapai repository tanpa `CircularDependencyError`), Admin kantin read-only, dan tidak ada akses detail transaksi.

### Gerbang Verifikasi M4
- [ ] `dart format --output=none --set-exit-if-changed lib test`
- [ ] `flutter analyze --no-pub --fatal-infos --fatal-warnings lib test`
- [ ] `flutter test --no-pub`
- [ ] Audit Architect: 0 `CircularDependencyError`, 0 warna hex hardcoded, 0 HTTP di `presentation/`.

---

## M5 — AI Food Assistant & Realtime/Push Notifications

Status: `[ ] BELUM`
**Peran Aktif:** `03_ui_agent.md` → `04_logic_agent.md` → `02_architect_enforcer_agent.md` + `05_qa_reviewer_agent.md`
**Dokumen Wajib Dibaca:**
- `docs/ui/ai/UI-AI-001_food_assistant_chat_dan_rekomendasi.md`, `docs/business/06_AI_Food_Assistant_Business_Specification_v1.0.md`
- `docs/development/notifications/REALTIME_PUSH_FINALIZATION.md`
- Kontrak aktual backend: `server/backend/lib/src/modules/ai/` & `server/backend/lib/src/modules/notifications/`

### Target Scope & Checklist
- [ ] **AI Food Assistant (`app/lib/features/ai/`):**
  - `food_assistant_page.dart` (`UI-AI-001`, subhalaman tanpa bottom nav): AppBar `Food Assistant`, indikator kuota HANYA jika dikirim backend (jangan hardcode `10/10`), chat bubble sederhana, quick suggestion chips, kartu rekomendasi katalog nyata dengan aksi tunggal **Lihat Detail** (buka `UI-CUSTOMER-003`), label jelas untuk jawaban kuliner umum non-katalog, input bawah aman keyboard.
  - **Guard `AI-005`:** Dilarang menambah aksi add-to-cart atau checkout otomatis dari AI.
  - Dukung penuh **Catalog Fallback** saat AI nonaktif/kuota habis tanpa mengurangi kuota.
- [ ] **Realtime & Push Notifications (`app/lib/features/notifications/`):**
  - Klien SSE `/v1/notifications/stream` + refresh REST otoritatif saat sinyal masuk atau koneksi pulih (notifikasi bukan sumber kebenaran status).
  - Registrasi (`POST /v1/notifications/devices`) & pencabutan (`DELETE /v1/notifications/devices/<deviceId>`) saat login, token refresh, logout, dan ganti akun (R2).
  - Boundary FCM Android non-secret yang degradasi aman (tidak crash) saat `google-services.json` belum ada.
  - Coordinator tap notifikasi (foreground, background, cold-start) dengan deduplikasi `event_id` dan guard otorisasi ketat (tolak unauthenticated, profil belum lengkap, Admin, serta eskalasi Customer → Owner).
- [ ] **Test (`app/test/features/ai/` & `app/test/features/notifications/`):** Chat + fallback + Lihat Detail tanpa mutasi keranjang; guard otorisasi push + logout cleanup R2.

### Gerbang Verifikasi M5
- [ ] `dart format --output=none --set-exit-if-changed lib test`
- [ ] `flutter analyze --no-pub --fatal-infos --fatal-warnings lib test`
- [ ] `flutter test --no-pub`
- [ ] Audit Architect: 0 API key Gemini/FCM di `app/`, 0 warna hex hardcoded, 0 HTTP di `presentation/`.

---

## M6 — Final App Wiring, Full Audit (Architect + QA), & Build APK Debug

Status: `[ ] BELUM`
**Peran Aktif:** `04_logic_agent.md` → `02_architect_enforcer_agent.md` + `05_qa_reviewer_agent.md`

### Target Scope & Checklist
- [ ] **Final App Wiring (`app/lib/main.dart`, `app/lib/app/`, `app/lib/core/router/`):**
  - Sambungkan seluruh alur: Splash/Session Restore → Auth (Login, Register 2 langkah, Verify Email, Forgot/Reset) → Role Router otoritatif backend (Customer Shell / Owner Shell / Admin Shell) + perpindahan area Owner ↔ Customer tanpa ubah role DB + deep link & push tap coordinator + `ThemeMode` (`KcTheme.light`, `KcTheme.dark`, system).
  - Pastikan label launcher Android di `AndroidManifest.xml` / `strings.xml` adalah **"Kantin Cerdas"** dan `git ls-files` bersih dari `.env`, `google-services.json`, `key.properties`, `*.jks`, `*.keystore`.
- [ ] **Audit Forensik Menyeluruh:**
  - Verifikasi 3 layar `LOCKED` (`UI-AUTH-001`, `UI-CUSTOMER-001`, `UI-CUSTOMER-002`) tetap 100% patuh.
  - Verifikasi 0 warna hex hardcoded di luar `app/lib/theme/`, 0 HTTP/Supabase di seluruh `presentation/`, dan 0 fitur terlarang MVP.
  - Pastikan tidak ada test yang di-`skip` atau mock palsu.
- [ ] **Gerbang Verifikasi Akhir (Semua Wajib PASS 100%):**
  - [ ] `app/`: `dart format --output=none --set-exit-if-changed lib test`
  - [ ] `app/`: `flutter analyze --no-pub --fatal-infos --fatal-warnings lib test`
  - [ ] `app/`: `flutter test --no-pub`
  - [ ] `app/`: `flutter build apk --debug`
  - [ ] `server/backend/`: `dart analyze --fatal-infos --fatal-warnings`
  - [ ] `server/backend/`: `dart test`

---

## M7 — Deployment & QA Hosted (Manual Pemilik Proyek — Di Luar Scope AI Lokal)

Status: `[ ] MENUNGGU AKSI MANUAL PEMILIK PROYEK` *(AI DILARANG mengarang atau menandai selesai)*

- [ ] Terapkan 8 migrasi SQL ke proyek Supabase Cloud baru + konfigurasi SMTP, Redirect URLs, & uji hosted **A1–A4**.
- [ ] Deploy `server/backend/` ke Railway + isi Environment Variables/Secrets (tanpa `SERVER_PORT`, dengan `SECURITY_ALLOWED_HOSTS` + `healthcheck.railway.app`).
- [ ] Migrasi terkoordinasi `applicationId` ke `id.kantincerdas.app` + pasang `google-services.json` (ignored Git) & keystore rilis resmi.
- [ ] Keputusan autentikasi FCM HTTP v1 *keyless* (karena kebijakan GCP `iam.disableServiceAccountKeyCreation`).
- [ ] Pengujian QA pada perangkat Android fisik (Code 128 P1, push & logout 2 perangkat R1/R2, checkout konkuren).