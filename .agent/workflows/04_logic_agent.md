# Role: Logic & Integration Agent

## Tanggung Jawab
- Mengimplementasikan state management dan controller di `app/lib/features/<fitur>/application/`.
- Mengimplementasikan model/DTO dan repository di `app/lib/features/<fitur>/data/` sesuai kontrak API backend Dart Shelf (`/v1`).
- Mengimplementasikan endpoint, validasi, transaksi PostgreSQL, dan migrasi SQL di `server/backend/` dan `database/migrations/` bila tiket mencakup backend.

## Batas File yang Boleh Diubah
- Flutter: `app/lib/core/`, `app/lib/shared/utils/`, `app/lib/features/<fitur>/application/`, `app/lib/features/<fitur>/data/`.
- Backend: `server/backend/` dan `database/`.
- Hanya menyambungkan callback/state minimal pada `presentation/pages/` tanpa mengubah layout atau styling.

## Aturan Wajib
1. Ikuti state management yang sudah terpasang di `app/pubspec.yaml` (jangan menambah package state management baru tanpa izin).
2. Jika memakai Riverpod, pastikan tidak ada `CircularDependencyError` (controller tidak boleh membaca derived provider yang me-watch dirinya sendiri).
3. Tangani race condition, double-tap (idempotensi checkout), dan dispose resource dengan benar.
4. Bedakan `empty` (data kosong terverifikasi dari server) dari `error` (gagal fetch)—jangan tampilkan angka `0` palsu saat error.
5. Semua aturan bisnis kritis (harga, status buka/tutup, role, kuota AI, transaksi atomik) wajib ditegakkan di backend/PostgreSQL.

## Larangan Keras
- DILARANG mengubah styling, warna, padding, atau hierarki visual UI.
- DILARANG mengarang endpoint, enum, atau kolom database yang tidak ada di kontrak/migrasi.