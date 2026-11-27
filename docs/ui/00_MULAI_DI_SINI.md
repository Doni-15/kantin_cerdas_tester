# Kantin Cerdas — Paket Spesifikasi UI/UX Per Layar

**Edisi:** 2026-11-19 · **Target MVP:** Android terlebih dahulu · **Bahasa:** Indonesia (`id-ID`) · **Ruang lingkup:** UI/UX, bukan pengganti aturan bisnis atau bukti implementasi.

## 1. Cara memakai paket dalam AI / Codex

1. Baca file INI terlebih dahulu (**wajib**).
2. Baca `shared/01_STATUS_DAN_SUMBER.md` dan `shared/02_SCOPE_DAN_ATURAN_RINGKAS.md` **sekali per sesi kerja**.
3. Saat mengerjakan satu layar, cukup baca `shared/03_DESIGN_SYSTEM.md`, `shared/04_NAVIGASI.md`, `shared/06_STATES_LOADING_ERROR.md`, dan **file layar terkait**. Untuk order, baca juga `shared/07_STATUS_PESANAN.md`.
4. Jika menyambungkan backend, **baca spesifikasi bisnis terbaru yang terpisah**, bukan menebak endpoint dari berkas UI. Berkas ini tidak menetapkan API, tabel SQL, provider Riverpod, dan route string yang belum dibuktikan.
5. Jangan mengimplementasikan seluruh modul sekaligus. Kerjakan per fitur: UI → backend → integrasi → pengujian → fitur berikutnya.

## 2. Istilah status (WAJIB DIBEDAKAN)

| Status | Artinya |
|---|---|
| `LOCKED` pada **desain UI** | User secara eksplisit mengunci rancangan visual layar. Jangan mengubah tanpa persetujuan. |
| `DRAFT` pada **desain UI** | Sudah divisualisasikan atau mendapat komentar positif, tetapi **belum secara eksplisit dikunci**. Jangan mengklaim FINAL atau mengubahnya secara sepihak. |
| `LOCKED` pada **aturan bisnis** | Berlaku meskipun rancangan UI masih DRAFT; rujuk dokumen bisnis resminya. |
| `PROPOSED` / `OPEN` | Opsi implementasi atau detail UI belum disetujui; jangan ubah menjadi kewajiban bisnis. |
| `VERIFICATION_REQUIRED` | Butuh uji kode/layanan/perangkat; tidak boleh dianggap berhasil hanya dari dokumen. |

**Yang sudah LOCKED pada UI:** `UI-AUTH-001` Login; `UI-CUSTOMER-001` Beranda; `UI-CUSTOMER-002` Detail Kantin & Daftar Menu. Semua layar UI lain dalam paket ini DRAFT. **Semua 58 aturan bisnis baseline tetap mengikuti spesifikasi bisnis sumber**, termasuk amendemen ORDER-013B (Gagal Diambil).

## 3. Peta folder

| Folder | Berisi |
|---|---|
| `shared/` | Prioritas keputusan, scope, desain, navigasi, state, status order, data UI, QA, koreksi sumber, dan playbook AI |
| `auth/` | Spesifikasi UI Authentication lama yang dipertahankan **per file** dari paket sebelumnya; catatan integrasi di `auth/00_GATEWAY.md` |
| `customer/` | 11 file, satu berkas untuk satu layar / area layar Customer |
| `owner/` | 8 file, satu berkas untuk satu area Owner |
| `admin/` | 5 file, satu berkas untuk satu area Admin |
| `ai/` | 1 file Food Assistant |
| `manifest.json` | Indeks mesin: ID → file, status, dependensi bisnis |

## 4. Aturan pembacaan untuk AI

- **Jangan menarik fitur dari screenshot/wireframe secara harfiah.** Nama, harga, waktu, nama kantin/customer, kuota, dan ikon pada simulasi hanyalah **data contoh**, kecuali dinyatakan sebagai label UI nyata.
- **Dilarang mengarang** data, state bisnis, endpoint, aset, nomor pesanan, harga, stok, rating, laporan keuangan, atau hak role.
- Setiap aksi bisnis harus menunggu konfirmasi backend. Jangan menganggap klik pada widget simulasi sebagai transaksi nyata.
- Tidak perlu memuat semua dokumen ke konteks AI sekaligus: **pilih satu task dan satu file layar**.
- Jika dokumen UI bertentangan dengan bisnis LOCKED, ikuti bisnis dan laporkan ketidaksesuaian pada review UI. Lihat `shared/11_KOREKSI_DAN_OPEN_ISSUES.md`.

## 5. Komponen HTML di Markdown

Gunakan Markdown biasa untuk spesifikasi utama (paling stabil dibaca AI). Tag HTML ringan seperti `<details><summary>...</summary>...</details>` boleh dipakai pada *lampiran panjang*, tetapi **informasi wajib, status, validasi, atau guard tidak boleh disembunyikan di dalam details**. Jangan menggunakan HTML sebagai source-of-truth struktur widget Flutter.

## 6. Apa yang paket ini tidak klaim

- Tidak membuktikan aplikasi sudah diimplementasikan, lulus build, atau terintegrasi.
- Kebijakan linking mengikuti [amendemen AUTH-005/AUTH-005A](../../development/Kantin_Cerdas_AUTH_005A_Amendment_Final/AMENDEMEN_AUTH_005_005A_2026-11-20.md).
- Tidak menjamin kelayakan atau harga Free Tier Gemini, legalitas layanan terhadap audiens, atau kebijakan Google Play. Semua masih perlu validasi sebelum rilis.
- Tidak mengubah file repository atau dokumen bisnis lama.

**Mulai tugas spesifik:** buka `shared/12_PLAYBOOK_AI.md`, lalu file UI yang relevan dari `manifest.json`.
