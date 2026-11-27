import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/shared/utils/kc_formatters.dart';

void main() {
  group('KcFormatters.idr', () {
    test('memformat nominal bulat IDR ke format id-ID tanpa desimal', () {
      expect(KcFormatters.idr(0), 'Rp0');
      expect(KcFormatters.idr(500), 'Rp500');
      expect(KcFormatters.idr(15000), 'Rp15.000');
      expect(KcFormatters.idr(1250000), 'Rp1.250.000');
      expect(KcFormatters.idr(-5000), '-Rp5.000');
    });
  });

  group('KcFormatters WIB (Asia/Jakarta)', () {
    test(
      'mengonversi UTC ke UTC+7 melintasi pergantian hari dengan akurat',
      () {
        // 2026-11-26 18:30 UTC == 2026-11-27 01:30 WIB
        final utc = DateTime.utc(2026, 11, 26, 18, 30);

        expect(KcFormatters.wibTime(utc), '01:30 WIB');
        expect(KcFormatters.wibDate(utc), '27 Nov 2026');
        expect(KcFormatters.wibDateTime(utc), '27 Nov 2026, 01:30 WIB');
        expect(KcFormatters.wibDateKey(utc), '2026-11-27');
      },
    );

    test('memformat jam & menit dengan nol di depan', () {
      final utc = DateTime.utc(2026, 5, 1, 2, 5); // 09:05 WIB, Mei
      expect(KcFormatters.wibTime(utc), '09:05 WIB');
      expect(KcFormatters.wibDate(utc), '1 Mei 2026');
      expect(KcFormatters.wibDateKey(utc), '2026-05-01');
    });
  });
}
