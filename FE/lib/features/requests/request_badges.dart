import 'package:material_ui/material_ui.dart';

(Color, Color) requestStatusBadgeStyle(String status) {
  switch (status) {
    case 'NEW':
      return (const Color(0xFF1D4ED8), const Color(0xFFDBEAFE));
    case 'IN_PROGRESS':
      return (const Color(0xFFB45309), const Color(0xFFFEF3C7));
    case 'RESOLVED':
      return (const Color(0xFF15803D), const Color(0xFFDCFCE7));
    case 'REJECTED':
      return (const Color(0xFFB91C1C), const Color(0xFFFEE2E2));
    case 'CANCELLED':
    default:
      return (const Color(0xFF475569), const Color(0xFFF1F5F9));
  }
}

String requestStatusText(String? status) {
  switch (status) {
    case 'NEW':
      return 'Mới gửi';
    case 'IN_PROGRESS':
      return 'Đang xử lý';
    case 'RESOLVED':
      return 'Đã giải quyết';
    case 'REJECTED':
      return 'Từ chối';
    case 'CANCELLED':
      return 'Đã hủy';
    default:
      return status ?? '';
  }
}

class RequestStatusBadge extends StatelessWidget {
  final String status;
  final String? label;
  final double horizontalPadding;
  final double verticalPadding;
  final double fontSize;

  const RequestStatusBadge({
    super.key,
    required this.status,
    this.label,
    this.horizontalPadding = 8,
    this.verticalPadding = 3,
    this.fontSize = 11,
  });

  @override
  Widget build(BuildContext context) {
    final badge = requestStatusBadgeStyle(status);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: verticalPadding,
      ),
      decoration: BoxDecoration(
        color: badge.$2,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label ?? requestStatusText(status),
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          color: badge.$1,
        ),
      ),
    );
  }
}
