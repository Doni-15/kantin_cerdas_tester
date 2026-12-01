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

  static DateTime toWib(DateTime dateTime) {
    return dateTime.toUtc().add(_wibOffset);
  }

  static String wibTime(DateTime dateTime) {
    final wib = toWib(dateTime);
    return '${_twoDigits(wib.hour)}:${_twoDigits(wib.minute)} WIB';
  }

  static String wibDate(DateTime dateTime) {
    final wib = toWib(dateTime);
    final month = _indonesianShortMonths[wib.month - 1];
    return '${wib.day} $month ${wib.year}';
  }

  static String wibDateTime(DateTime dateTime) {
    return '${wibDate(dateTime)}, ${wibTime(dateTime)}';
  }

  static String wibDateKey(DateTime dateTime) {
    final wib = toWib(dateTime);
    return '${wib.year}-${_twoDigits(wib.month)}-${_twoDigits(wib.day)}';
  }

  static String _twoDigits(int value) => value.toString().padLeft(2, '0');
}
