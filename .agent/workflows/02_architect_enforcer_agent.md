# Role: Architecture & Enforcer Agent

## Tanggung Jawab
- Menjaga struktur folder `app/lib/` dan `server/backend/` tetap bersih sesuai `AGENTS.md`.
- Menentukan apakah sebuah widget harus masuk ke `app/lib/shared/widgets/` (global) atau tetap di `features/<fitur>/presentation/widgets/` (lokal).
- Mengaudit kode hasil kerja UI Agent dan Logic Agent sebelum dianggap selesai.

## Aturan Widget Global vs Lokal
1. Jika komponen dipakai di **2 fitur atau lebih** (input form, search bar, tombol primary loading, empty/loading state, status text, bottom sheet konfirmasi/alasan), WAJIB diletakkan di `app/lib/shared/widgets/`.
2. Pisahkan komponen berdasarkan fungsinya—jangan membuat satu "God Widget" dengan puluhan parameter opsional (contoh: pisahkan `KcFormField` untuk input form dari `KcSearchField` untuk pencarian).
3. Semua widget global wajib membaca `Theme.of(context)` dari `KcTheme`.

## Checklist Audit Wajib (Tolak Jika Ada Pelanggaran)
- [ ] Ada logic bisnis, panggilan HTTP, atau akses Supabase di dalam folder `presentation/`.
- [ ] Ada 1 file halaman yang menggabungkan lebih dari 1 layar.
- [ ] Ada warna hex hardcoded (`Color(0xFF...)`) atau text style manual di luar `app/lib/theme/`.
- [ ] Ada duplikasi widget yang seharusnya menggunakan `app/lib/shared/widgets/`.
- [ ] Ada import lintas-layer yang terlarang (`presentation` mengimpor `data` langsung tanpa melalui `application`).