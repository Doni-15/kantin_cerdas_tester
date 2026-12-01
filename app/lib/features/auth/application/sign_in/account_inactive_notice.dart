/// Pemberitahuan terstruktur saat login ditolak karena akun dinonaktifkan Admin.
class AccountInactiveNotice {
  const AccountInactiveNotice({
    required this.id,
    required this.message,
    this.reason,
  });

  final int id;
  final String message;
  final String? reason;
}
