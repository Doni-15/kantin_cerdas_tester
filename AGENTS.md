# AGENTS.md — Aturan Global Proyek Kantin Cerdas

Dokumen ini adalah aturan wajib bagi seluruh AI Agent (Codex, Antigravity, dll.) yang bekerja di repository `kantin-cerdas`.

## 1. Prioritas Sumber Kebenaran (Conflict Resolution)
Jika terjadi pertentangan antar dokumen atau kode, ikuti urutan otoritas berikut:
1. **Spesifikasi Bisnis FINAL · LOCKED** (01_Order s.d. 06_AI + amendemen resmi seperti ORDER-013B `Gagal Diambil` dan AUTH-005A).
2. **Spesifikasi UI FINAL · LOCKED**: `UI-AUTH-001` (Login), `UI-CUSTOMER-001` (Beranda Customer), `UI-CUSTOMER-002` (Detail Kantin). Dilarang mengubah hierarki/copy tanpa persetujuan eksplisit pemilik proyek.
3. **Kode Tema Nyata** di `app/lib/theme/` (7 file `KcTheme`). Nilai token kode menang atas sketsa visual.
4. **Spesifikasi UI DRAFT** (layar selain 3 layar LOCKED di atas). Jangan pernah melabelinya sebagai LOCKED.
5. **Kode Existing di Repo**.

Jika ada konflik yang tidak bisa diselesaikan tanpa melanggar prioritas di atas: **STOP dan laporkan blocker**. Dilarang mengarang solusi sendiri.

## 2. Batas Keras MVP (Dilarang Ditambahkan)
- Target utama: **Android-first**, bahasa Indonesia (`id-ID`), mata uang `IDR` bulat, timezone `Asia/Jakarta` (WIB).
- Model transaksi: **1 kantin per keranjang**, **self-pickup**, **bayar tunai saat serah terima**.
- **DILARANG membuat fitur:** delivery/ongkir, pembayaran digital, rating/ulasan, promo/diskon, varian/topping, stok numerik, unpublish kantin, hapus menu permanen, auto-timeout pesanan, grafik pendapatan/keuangan, pemilihan universitas di Beranda Customer, atau AI add-to-cart/auto-checkout.

## 3. Struktur Folder & Pemisahan Tanggung Jawab (Separation of Concerns)
Semua kode Flutter di `app/lib/` wajib mematuhi batas layer berikut:
- `app/lib/theme/` — **[READ-ONLY]** 7 file `KcTheme`. Dilarang hardcode warna hex (`Color(0xFF...)`) atau gaya teks di luar folder ini.
- `app/lib/core/` — Konfigurasi publik, HTTP client ke backend Shelf (`/v1`), router & guard.
- `app/lib/shared/widgets/` — **Global reusable widgets** (dipakai di >= 2 fitur, misal `KcFormField`, `KcSearchField`, `KcPrimaryButton`, `KcEmptyState`, `KcLoadingState`, `KcStatusText`, `KcConfirmSheet`, `KcReasonSheet`).
- `app/lib/shared/utils/` — Formatter IDR, WIB, validator murni.
- `app/lib/features/<nama_fitur>/`
  - `presentation/pages/` — 1 file = 1 layar (`login_page.dart`, `register_step1_page.dart`, dll.). **Hanya UI**, dilarang ada logic bisnis/HTTP/Supabase.
  - `presentation/widgets/` — Widget lokal khusus 1 fitur saja.
  - `application/` — State & Controller/Notifier (mengikuti state management yang disepakati di `pubspec.yaml`).
  - `data/` — Model/DTO & Repository yang berkomunikasi dengan backend Dart Shelf (`/v1`).

## 4. Aturan Keamanan & Anti-Halu
- **Otorisasi di Server:** UI boleh menyembunyikan tombol sesuai role, tetapi tidak pernah menjadi penentu hak akses. Role & status akun selalu berasal dari backend Shelf.
- **Zero Secrets:** Dilarang keras menaruh service role key, API key Gemini, password SMTP, atau kredensial FCM di `app/`, dokumen, atau commit Git.
- **Satu Tugas = Satu Branch:** Kerjakan hanya 1 tiket/layar per sesi. Dilarang refactor file di luar cakupan tugas.
- **Dilarang Klaim Palsu:** Jangan pernah mengklaim "sudah lulus tes" jika perintah `analyze`/`test` tidak benar-benar dijalankan.

## 5. Verifikasi Wajib Sebelum Selesai
- Flutter (`app/`): `flutter analyze --no-pub --fatal-infos --fatal-warnings lib test` dan `flutter test --no-pub`
- Backend (`server/backend/`): `dart analyze --fatal-infos --fatal-warnings` dan `dart test`