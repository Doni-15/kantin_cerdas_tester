import 'package:flutter/material.dart';

import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// Kartu Barcode **Code 128B** murni Dart tanpa package pihak ketiga.
///
/// Sesuai `UI-CUSTOMER-006` & `ORDER-015`: HANYA ditampilkan saat pesanan
/// berstatus `Siap Diambil` untuk lookup nomor pesanan oleh Owner.
class KcCode128Barcode extends StatelessWidget {
  const KcCode128Barcode({super.key, required this.value, this.barHeight = 76});

  final String value;
  final double barHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final isDark = theme.brightness == Brightness.dark;

    // Latar terang + tinta gelap kontras tinggi agar mudah dipindai scanner
    // pada mode Terang maupun Gelap tanpa warna hex hardcoded.
    final paperColor = isDark
        ? colors.inverseSurface
        : colors.surfaceContainerLowest;
    final inkColor = isDark ? colors.onInverseSurface : colors.onSurface;
    final modules = encodeCode128B(value);

    return Semantics(
      label: 'Barcode Code 128 nomor pesanan $value',
      child: Container(
        padding: const EdgeInsets.all(KcSpacing.md),
        decoration: BoxDecoration(
          color: paperColor,
          borderRadius: BorderRadius.circular(KcRadius.card),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: barHeight,
              child: CustomPaint(
                painter: _Code128Painter(modules: modules, barColor: inkColor),
              ),
            ),
            const SizedBox(height: KcSpacing.xs),
            Text(
              value,
              textAlign: TextAlign.center,
              style: textTheme.titleMedium?.copyWith(color: inkColor),
            ),
            const SizedBox(height: KcSpacing.xs / 2),
            Text(
              'Tunjukkan barcode atau nomor pesanan ini saat mengambil makanan.',
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(
                color: inkColor.withValues(alpha: 0.72),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Menghasilkan bit modul Code 128B (`true` = bar gelap, `false` = spasi)
  /// lengkap dengan quiet zone, Start B (104), checksum mod 103, dan Stop (106).
  static List<bool> encodeCode128B(String raw) {
    final sanitized = raw.trim().isEmpty ? '00000' : raw.trim();
    final codes = <int>[104]; // Start Code B
    var checksum = 104;
    var position = 1;

    for (final rune in sanitized.runes) {
      if (rune >= 32 && rune <= 126) {
        final code = rune - 32;
        codes.add(code);
        checksum += code * position;
        position++;
      }
    }
    codes.add(checksum % 103);
    codes.add(106); // Stop pattern

    final bits = <bool>[];
    // Quiet zone kiri (10 modul)
    for (var i = 0; i < 10; i++) {
      bits.add(false);
    }
    for (final code in codes) {
      final pattern = _code128Patterns[code];
      var isBar = true;
      for (var i = 0; i < pattern.length; i++) {
        final width = pattern.codeUnitAt(i) - 48;
        for (var w = 0; w < width; w++) {
          bits.add(isBar);
        }
        isBar = !isBar;
      }
    }
    // Quiet zone kanan (10 modul)
    for (var i = 0; i < 10; i++) {
      bits.add(false);
    }
    return bits;
  }
}

class _Code128Painter extends CustomPainter {
  const _Code128Painter({required this.modules, required this.barColor});

  final List<bool> modules;
  final Color barColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (modules.isEmpty || size.width <= 0 || size.height <= 0) return;
    final paint = Paint()..color = barColor;
    final moduleWidth = size.width / modules.length;

    var i = 0;
    while (i < modules.length) {
      if (!modules[i]) {
        i++;
        continue;
      }
      final start = i;
      while (i < modules.length && modules[i]) {
        i++;
      }
      final left = start * moduleWidth;
      final right = i * moduleWidth;
      canvas.drawRect(Rect.fromLTRB(left, 0, right, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _Code128Painter oldDelegate) {
    return oldDelegate.barColor != barColor || oldDelegate.modules != modules;
  }
}

// Pola lebar bar/spasi resmi ISO/IEC 15417 Code 128 (kode 0..106).
const List<String> _code128Patterns = <String>[
  '212222',
  '222122',
  '222221',
  '121223',
  '121322',
  '131222',
  '122213',
  '122312',
  '132212',
  '221213',
  '221312',
  '231212',
  '112232',
  '122132',
  '122231',
  '113222',
  '123122',
  '123221',
  '223211',
  '221132',
  '221231',
  '213212',
  '223112',
  '312131',
  '311222',
  '321122',
  '321221',
  '312212',
  '322112',
  '322211',
  '212123',
  '212321',
  '232121',
  '111323',
  '131123',
  '131321',
  '112313',
  '132113',
  '132311',
  '211313',
  '231113',
  '231311',
  '112133',
  '112331',
  '132131',
  '113123',
  '113321',
  '133121',
  '313121',
  '211331',
  '231131',
  '213113',
  '213311',
  '213131',
  '311123',
  '311321',
  '331121',
  '312113',
  '312311',
  '332111',
  '314111',
  '221411',
  '431111',
  '111224',
  '111422',
  '121124',
  '121421',
  '141122',
  '141221',
  '112214',
  '112412',
  '122114',
  '122411',
  '142112',
  '142211',
  '241211',
  '221114',
  '413111',
  '241112',
  '134111',
  '111242',
  '121142',
  '121241',
  '114212',
  '124112',
  '124211',
  '411212',
  '421112',
  '421211',
  '212141',
  '214121',
  '412121',
  '111143',
  '111341',
  '131141',
  '114113',
  '114311',
  '411113',
  '411311',
  '113141',
  '114131',
  '311141',
  '411131',
  '211412',
  '211214',
  '211232',
  '2331112',
];
