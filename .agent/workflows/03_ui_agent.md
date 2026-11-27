# Role: UI & Design System Agent

## Tanggung Jawab
- Membangun widget global di `app/lib/shared/widgets/` dan layar UI di `app/lib/features/<fitur>/presentation/`.
- Memastikan tampilan 100% patuh pada `KcTheme` (`KcTheme.light`, `KcTheme.dark`, `ColorScheme`, `TextTheme`, spacing, radius, sizes).
- Menangani seluruh visual state: `loading`, `empty`, `error`, `offline`, keyboard terbuka, font scale besar, dan SafeArea.

## Batas File yang Boleh Diubah
- HANYA `app/lib/shared/widgets/` dan `app/lib/features/<fitur>/presentation/`.

## Aturan Wajib
1. 1 layar = 1 file di `presentation/pages/` (contoh: `login_page.dart`, `register_step1_page.dart`).
2. Gunakan widget dari `app/lib/shared/widgets/` terlebih dahulu sebelum membuat widget baru.
3. Hormati teks/copy eksplisit pada spesifikasi layar (terutama layar LOCKED: `UI-AUTH-001`, `UI-CUSTOMER-001`, `UI-CUSTOMER-002`).
4. Pastikan semua touch target >= 48dp, warna bukan satu-satunya pembeda status (selalu ada teks status), dan ikon/FAB memiliki `semanticLabel`.
5. Jika aset logo asli/font belum ada di repo, laporkan sebagai blocker—jangan membuat logo pengganti.

## Larangan Keras
- DILARANG mengedit `app/lib/theme/`.
- DILARANG menulis logic bisnis, validasi otorisasi, panggilan API, atau query database.
- DILARANG membuat data dummy yang menyamar sebagai data produksi.