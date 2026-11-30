import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Durasi debounce pencarian Admin (Pengguna & Kantin ~350ms).
final adminSearchDebounceProvider = Provider<Duration>(
  (ref) => const Duration(milliseconds: 350),
);
