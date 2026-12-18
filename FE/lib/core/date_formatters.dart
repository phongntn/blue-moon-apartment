String _twoDigits(int n) => n.toString().padLeft(2, '0');

/// Định dạng DateTime local sang `dd/MM/yyyy`
String formatDate(DateTime dt) {
  final local = dt.toLocal();
  return '${_twoDigits(local.day)}/${_twoDigits(local.month)}/${local.year}';
}

/// Định dạng DateTime local sang `dd/MM/yyyy HH:mm`
String formatDateTime(DateTime dt) {
  final local = dt.toLocal();
  return '${formatDate(local)} ${_twoDigits(local.hour)}:${_twoDigits(local.minute)}';
}

/// Định dạng DateTime sang chuỗi ISO ngày thuần `YYYY-MM-DD` (dùng gửi payload API)
String formatIsoDate(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  return '$y-${_twoDigits(dt.month)}-${_twoDigits(dt.day)}';
}

/// Chuẩn hóa chuỗi ngày (`YYYY-MM-DD` hoặc ISO UTC) sang `dd/MM/yyyy`
String formatDateString(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return raw;

  final dateOnlyMatch = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})$',
  ).firstMatch(trimmed);
  if (dateOnlyMatch != null) {
    return '${dateOnlyMatch.group(3)}/${dateOnlyMatch.group(2)}/${dateOnlyMatch.group(1)}';
  }

  final parsed = DateTime.tryParse(trimmed);
  if (parsed == null) return raw;
  return formatDate(parsed);
}

/// Định dạng kỳ hóa đơn `YYYY-MM` sang `Tháng MM/YYYY`
String formatPeriodLabel(String period) {
  final parts = period.split('-');
  if (parts.length == 2) {
    return 'Tháng ${parts[1]}/${parts[0]}';
  }
  return period;
}
