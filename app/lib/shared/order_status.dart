import 'package:kantin_cerdas/shared/utils/kc_status_tone.dart';

enum KcOrderStatus {
  menungguKonfirmasi('menunggu_konfirmasi', 'Menunggu Konfirmasi', true),
  diproses('diproses', 'Diproses', true),
  siapDiambil('siap_diambil', 'Siap Diambil', true),
  selesai('selesai', 'Selesai', false),
  dibatalkan('dibatalkan', 'Dibatalkan', false),
  ditolak('ditolak', 'Ditolak', false),
  gagalDipenuhi('gagal_dipenuhi', 'Gagal Dipenuhi', false),
  tidakDiambil('tidak_diambil', 'Tidak Diambil', false),
  gagalDiambil('gagal_diambil', 'Gagal Diambil', false);

  const KcOrderStatus(this.wireValue, this.label, this.isActive);

  final String wireValue;
  final String label;
  final bool isActive;

  bool get isTerminal => !isActive;
  bool get showsBarcode => this == KcOrderStatus.siapDiambil;

  bool get showsReason =>
      this == KcOrderStatus.ditolak ||
      this == KcOrderStatus.gagalDipenuhi ||
      this == KcOrderStatus.gagalDiambil;

  KcStatusTone get statusTone => switch (this) {
    KcOrderStatus.menungguKonfirmasi => KcStatusTone.waiting,
    KcOrderStatus.diproses => KcStatusTone.processing,
    KcOrderStatus.siapDiambil => KcStatusTone.ready,
    KcOrderStatus.selesai => KcStatusTone.completed,
    KcOrderStatus.dibatalkan ||
    KcOrderStatus.ditolak ||
    KcOrderStatus.gagalDipenuhi ||
    KcOrderStatus.tidakDiambil ||
    KcOrderStatus.gagalDiambil => KcStatusTone.error,
  };

  static KcOrderStatus fromWireValue(String raw) {
    final normalized = raw.trim().toLowerCase();
    for (final value in KcOrderStatus.values) {
      if (value.wireValue == normalized) return value;
    }
    throw FormatException('Status pesanan tidak dikenal: $raw');
  }
}

enum KcPaymentStatus {
  belumLunas('belum_lunas', 'Belum Lunas'),
  lunas('lunas', 'Lunas');

  const KcPaymentStatus(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static KcPaymentStatus fromWireValue(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'lunas' => KcPaymentStatus.lunas,
      'belum_lunas' => KcPaymentStatus.belumLunas,
      _ => throw FormatException('Status pembayaran tidak dikenal: $raw'),
    };
  }
}
