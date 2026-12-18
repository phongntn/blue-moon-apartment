class PaymentAlertItem {
  final String id;
  final String type;
  final String title;
  final String message;
  final String severity;
  final String invoiceId;
  final String dueDate;
  final DateTime deliveredAt;
  final DateTime? readAt;

  const PaymentAlertItem({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    required this.severity,
    required this.invoiceId,
    required this.dueDate,
    required this.deliveredAt,
    required this.readAt,
  });

  bool get isRead => readAt != null;

  PaymentAlertItem copyWith({DateTime? readAt}) {
    return PaymentAlertItem(
      id: id,
      type: type,
      title: title,
      message: message,
      severity: severity,
      invoiceId: invoiceId,
      dueDate: dueDate,
      deliveredAt: deliveredAt,
      readAt: readAt ?? this.readAt,
    );
  }

  factory PaymentAlertItem.fromJson(Map<String, dynamic> json) {
    return PaymentAlertItem(
      id: json['id'].toString(),
      type: (json['type'] as String?) ?? 'PAYMENT_DUE',
      title: (json['title'] as String?) ?? 'Nhắc hạn thanh toán',
      message: (json['message'] as String?) ?? '',
      severity: (json['severity'] as String?) ?? 'INFO',
      invoiceId: json['invoiceId'].toString(),
      dueDate: (json['dueDate'] as String?) ?? '',
      deliveredAt:
          DateTime.tryParse(json['deliveredAt']?.toString() ?? '') ??
          DateTime.now(),
      readAt: json['readAt'] == null
          ? null
          : DateTime.tryParse(json['readAt'].toString()),
    );
  }
}
