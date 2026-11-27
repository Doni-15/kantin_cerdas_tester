/// Utilitas pemformatan mata uang Rupiah bulat (id-ID) dan waktu WIB (Asia/Jakarta).
abstract final class KcFormatters {
  static const Duration _wibOffset = Duration(hours: 7);

  static const List<String> _indonesianShortMonths = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  /// Memformat nominal bulat IDR ke format Indonesia tanpa desimal,
  /// contoh: `15000` -> `Rp15.000`, `0` -> `Rp0`, `-5000` -> `-Rp5.000`.
  static String idr(int amount) {
    final isNegative = amount < 0;
    final digits = amount.abs().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      final remaining = digits.length - i;
      if (i > 0 && remaining % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(digits[i]);
    }
    return '${isNegative ? '-' : ''}Rp$buffer';
  }

  /// Mengonversi [dateTime] menjadi representasi UTC+7 (`Asia/Jakarta` / WIB).
  /// Komponen `year`, `month`, `day`, `hour`, `minute`, `second` pada nilai
  /// kembalian mewakili waktu dinding WIB.
  static DateTime toWib(DateTime dateTime) {
    return dateTime.toUtc().add(_wibOffset);
  }

  /// Memformat jam WIB, contoh: `09:05 WIB`.
  static String wibTime(DateTime dateTime) {
    final wib = toWib(dateTime);
    return '${_twoDigits(wib.hour)}:${_twoDigits(wib.minute)} WIB';
  }

  /// Memformat tanggal Indonesia WIB, contoh: `27 Nov 2026`.
  static String wibDate(DateTime dateTime) {
    final wib = toWib(dateTime);
    final month = _indonesianShortMonths[wib.month - 1];
    return '${wib.day} $month ${wib.year}';
  }

  /// Memformat tanggal & jam WIB, contoh: `27 Nov 2026, 19:30 WIB`.
  static String wibDateTime(DateTime dateTime) {
    return '${wibDate(dateTime)}, ${wibTime(dateTime)}';
  }

  /// Kunci tanggal bisnis WIB (`YYYY-MM-DD`).
  static String wibDateKey(DateTime dateTime) {
    final wib = toWib(dateTime);
    return '${wib.year}-${_twoDigits(wib.month)}-${_twoDigits(wib.day)}';
  }

  static String _twoDigits(int value) => value.toString().padLeft(2, '0');
}
