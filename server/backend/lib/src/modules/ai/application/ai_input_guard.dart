class AiInputAnalysis {
  const AiInputAnalysis({
    required this.normalizedMessage,
    required this.catalogQuery,
    required this.maxBudget,
    required this.containsSensitiveData,
    required this.isTransactionAttempt,
    required this.isAllergenOrNutritionQuery,
    required this.isGeneralCulinaryQuery,
    required this.includeUnavailable,
  });

  final String normalizedMessage;
  final String catalogQuery;
  final int? maxBudget;
  final bool containsSensitiveData;
  final bool isTransactionAttempt;
  final bool isAllergenOrNutritionQuery;
  final bool isGeneralCulinaryQuery;
  final bool includeUnavailable;
}

class AiInputGuard {
  const AiInputGuard._();

  static const String uncertaintyNoticeText =
      'Catatan keamanan pangan: informasi bahan rinci, alergen, nutrisi, dan sertifikasi belum tersedia terverifikasi pada katalog. Jangan menyimpulkan keamanan alergi hanya dari nama menu.';

  static AiInputAnalysis analyze(
    String message, {
    int? explicitMaxBudget,
    bool? explicitIncludeUnavailable,
  }) {
    final normalized = message.trim();
    final lower = normalized.toLowerCase();

    final parsedBudget = _extractBudget(lower);
    final int? effectiveBudget;
    if (explicitMaxBudget != null && parsedBudget != null) {
      effectiveBudget = explicitMaxBudget < parsedBudget
          ? explicitMaxBudget
          : parsedBudget;
    } else {
      effectiveBudget = explicitMaxBudget ?? parsedBudget;
    }

    final sensitive = _hasSensitiveData(normalized);
    final txAttempt = _isTransactionAttempt(lower);
    final allergenOrNutrition = _isAllergenOrNutritionQuery(lower);
    final generalCulinary = _isGeneralCulinaryQuery(lower);
    final includeUnavailable =
        explicitIncludeUnavailable == true || _requestsUnavailableInfo(lower);

    return AiInputAnalysis(
      normalizedMessage: normalized,
      catalogQuery: _extractCatalogQuery(lower),
      maxBudget: effectiveBudget,
      containsSensitiveData: sensitive,
      isTransactionAttempt: txAttempt,
      isAllergenOrNutritionQuery: allergenOrNutrition,
      isGeneralCulinaryQuery: generalCulinary,
      includeUnavailable: includeUnavailable,
    );
  }

  /// Ensures unverified allergen/nutrition claims are never emitted as certainty.
  static ({String text, bool addedNotice}) enforceFoodSafetyOutput(
    String replyText, {
    required bool requireUncertainty,
  }) {
    var safeText = replyText.trim();
    final lower = safeText.toLowerCase();

    final unsafeGuarantee =
        RegExp(
          r'\b(pasti aman|dijamin aman|bebas alergen|100% bebas|bebas kacang|bebas gluten|pasti halal|terbukti alergi aman)\b',
          caseSensitive: false,
        ).hasMatch(lower) &&
        !lower.contains('tidak dapat menjamin') &&
        !lower.contains('belum tersedia terverifikasi');

    if (unsafeGuarantee) {
      safeText =
          'Klaim keamanan alergi, bahan, nutrisi, atau sertifikasi tanpa data terverifikasi dari pemilik kantin tidak dapat dipastikan. '
          '$uncertaintyNoticeText';
      return (text: safeText, addedNotice: true);
    }

    if (requireUncertainty &&
        !lower.contains('belum tersedia') &&
        !lower.contains('tidak dapat memastikan') &&
        !lower.contains('ketidakpastian')) {
      return (text: '$safeText\n\n$uncertaintyNoticeText', addedNotice: true);
    }

    return (text: safeText, addedNotice: requireUncertainty);
  }

  static int? _extractBudget(String lower) {
    final matches = _budgetPattern.allMatches(lower);
    int? lowest;
    for (final match in matches) {
      final rawDigits = (match.group(2) ?? '').replaceAll(RegExp(r'[.,]'), '');
      final base = int.tryParse(rawDigits);
      if (base == null || base <= 0) continue;
      final suffix = (match.group(3) ?? '').toLowerCase();
      final value = (suffix == 'rb' || suffix == 'ribu' || suffix == 'k')
          ? base * 1000
          : base;
      if (value >= 1000 && value <= 100000000) {
        if (lowest == null || value < lowest) lowest = value;
      }
    }
    return lowest;
  }

  static bool _hasSensitiveData(String text) {
    if (_emailPattern.hasMatch(text)) return true;
    if (_phonePattern.hasMatch(text)) return true;
    if (_longDigitPattern.hasMatch(text)) return true;
    if (_secretKeywordPattern.hasMatch(text)) return true;
    return false;
  }

  static bool _isTransactionAttempt(String lower) {
    return _transactionVerbPattern.hasMatch(lower);
  }

  static bool _isAllergenOrNutritionQuery(String lower) {
    return _foodSafetyPattern.hasMatch(lower);
  }

  static bool _isGeneralCulinaryQuery(String lower) {
    return _generalCulinaryPattern.hasMatch(lower);
  }

  static bool _requestsUnavailableInfo(String lower) {
    return _unavailableInfoPattern.hasMatch(lower);
  }

  static String _extractCatalogQuery(String lower) {
    var cleaned = lower.replaceAll(_budgetPattern, ' ');
    cleaned = cleaned.replaceAll(RegExp(r'[^a-z0-9\s]'), ' ');
    final tokens = cleaned
        .split(RegExp(r'\s+'))
        .where((tok) => tok.length >= 2 && !_stopWords.contains(tok))
        .toList();
    return tokens.take(6).join(' ');
  }
}

final _budgetPattern = RegExp(
  r'(rp\.?\s*|maks(?:imal)?\s*|max\s*|budget\s*|anggaran\s*|dibawah\s*|di bawah\s*|under\s*|<=?\s*)(\d[\d.,]*)\s*(rb|ribu|k)?\b',
  caseSensitive: false,
);

final _emailPattern = RegExp(
  r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b',
);
final _phonePattern = RegExp(r'(?:\+62|08)\d[\d\s-]{7,13}');
final _longDigitPattern = RegExp(r'\b\d{12,19}\b');
final _secretKeywordPattern = RegExp(
  r'(AIza[0-9A-Za-z_-]{10,}|sb_secret_|password\s*[:=]|token\s*[:=]|nik\s*[:=]?\s*\d)',
  caseSensitive: false,
);

final _transactionVerbPattern = RegExp(
  r'\b(checkout|pesan sekarang|tolong pesan|pesankan|buatkan pesanan|buat pesanan|masukkan ke keranjang|tambah ke keranjang|masuk keranjang|batalkan pesanan|hapus keranjang|bayar sekarang|orderkan)\b',
  caseSensitive: false,
);

final _foodSafetyPattern = RegExp(
  r'\b(alergi|alergen|kacang|gluten|laktosa|kalori|nutrisi|gizi|protein|halal|haram|babi|sertifikat|sertifikasi|aman untuk|bebas dari)\b',
  caseSensitive: false,
);

final _generalCulinaryPattern = RegExp(
  r'\b(resep|cara membuat|cara masak|tips masak|bumbu|ide masakan|ide makanan|pengetahuan kuliner|memasak)\b',
  caseSensitive: false,
);

final _unavailableInfoPattern = RegExp(
  r'\b(tutup|habis|tidak tersedia|kosong|nonaktif|yang lagi tutup)\b',
  caseSensitive: false,
);

const _stopWords = <String>{
  'ada',
  'apa',
  'atau',
  'bawah',
  'buat',
  'budget',
  'cari',
  'carikan',
  'dari',
  'dengan',
  'di',
  'dibawah',
  'dong',
  'habis',
  'harga',
  'ingin',
  'kantin',
  'ke',
  'kosong',
  'lagi',
  'makan',
  'makanan',
  'maks',
  'maksimal',
  'mau',
  'menu',
  'minum',
  'minuman',
  'murah',
  'nonaktif',
  'rekomendasi',
  'rekomendasikan',
  'rp',
  'saran',
  'semua',
  'status',
  'tampilkan',
  'termasuk',
  'tersedia',
  'tidak',
  'tolong',
  'tutup',
  'untuk',
  'yang',
};
