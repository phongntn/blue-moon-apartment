import 'package:material_ui/material_ui.dart';

class StatusStyle {
  final String label;
  final Color backgroundColor;
  final Color borderColor;
  final Color textColor;
  final IconData icon;

  const StatusStyle({
    required this.label,
    required this.backgroundColor,
    required this.borderColor,
    required this.textColor,
    required this.icon,
  });
}

StatusStyle invoiceStatusStyle(String docStatus, String paymentStatus) {
  if (docStatus == 'CANCELLED' || paymentStatus == 'NOT_PAYABLE') {
    return const StatusStyle(
      label: 'Đã hủy',
      backgroundColor: Color(0xFFF1F5F9),
      borderColor: Color(0xFFCBD5E1),
      textColor: Color(0xFF475569),
      icon: Icons.cancel_outlined,
    );
  }
  switch (paymentStatus) {
    case 'PAID':
      return const StatusStyle(
        label: 'Đã thanh toán',
        backgroundColor: Color(0xFFECFDF5),
        borderColor: Color(0xFFA7F3D0),
        textColor: Color(0xFF047857),
        icon: Icons.check_circle_outline,
      );
    case 'OVERPAID':
      return const StatusStyle(
        label: 'Thanh toán dư',
        backgroundColor: Color(0xFFECFDF5),
        borderColor: Color(0xFFA7F3D0),
        textColor: Color(0xFF047857),
        icon: Icons.check_circle_outline,
      );
    case 'PARTIALLY_PAID':
      return const StatusStyle(
        label: 'Thanh toán một phần',
        backgroundColor: Color(0xFFFFFBEB),
        borderColor: Color(0xFFFDE68A),
        textColor: Color(0xFFB45309),
        icon: Icons.timelapse_outlined,
      );
    case 'UNPAID':
    default:
      return const StatusStyle(
        label: 'Chưa thanh toán',
        backgroundColor: Color(0xFFFEF2F2),
        borderColor: Color(0xFFFECACA),
        textColor: Color(0xFFB91C1C),
        icon: Icons.receipt_long_outlined,
      );
  }
}

StatusStyle paymentStatusStyle(String status) {
  switch (status) {
    case 'SUCCEEDED':
      return const StatusStyle(
        label: 'Thành công',
        backgroundColor: Color(0xFFECFDF5),
        borderColor: Color(0xFFA7F3D0),
        textColor: Color(0xFF047857),
        icon: Icons.check_circle_outline,
      );
    case 'PENDING':
      return const StatusStyle(
        label: 'Chờ xác nhận',
        backgroundColor: Color(0xFFEFF6FF),
        borderColor: Color(0xFFBFDBFE),
        textColor: Color(0xFF1D4ED8),
        icon: Icons.hourglass_top_outlined,
      );
    case 'FAILED':
      return const StatusStyle(
        label: 'Bị từ chối',
        backgroundColor: Color(0xFFFEF2F2),
        borderColor: Color(0xFFFECACA),
        textColor: Color(0xFFB91C1C),
        icon: Icons.error_outline,
      );
    case 'EXPIRED':
      return const StatusStyle(
        label: 'Hết hạn',
        backgroundColor: Color(0xFFFFFBEB),
        borderColor: Color(0xFFFDE68A),
        textColor: Color(0xFFB45309),
        icon: Icons.timer_off_outlined,
      );
    case 'CANCELLED':
    default:
      return const StatusStyle(
        label: 'Đã hủy',
        backgroundColor: Color(0xFFF1F5F9),
        borderColor: Color(0xFFCBD5E1),
        textColor: Color(0xFF475569),
        icon: Icons.cancel_outlined,
      );
  }
}

class BillingStatusBadge extends StatelessWidget {
  final StatusStyle style;

  const BillingStatusBadge({super.key, required this.style});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: style.backgroundColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: style.borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(style.icon, size: 13, color: style.textColor),
          const SizedBox(width: 4),
          Text(
            style.label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: style.textColor,
            ),
          ),
        ],
      ),
    );
  }
}
