class InvoiceIssuer {
  final String id;
  final String displayName;

  const InvoiceIssuer({
    required this.id,
    required this.displayName,
  });

  factory InvoiceIssuer.fromJson(Map<String, dynamic> json) {
    return InvoiceIssuer(
      id: json['id'].toString(),
      displayName: (json['displayName'] as String?) ?? 'Ban quản lý',
    );
  }
}

class InvoiceSummary {
  final String id;
  final String invoiceNumber;
  final String? apartmentId;
  final String? apartmentNumber;
  final String period;
  final String status;
  final DateTime? issuedAt;
  final InvoiceIssuer? issuedBy;
  final String dueDate;
  final int totalAmount;
  final int paidAmount;
  final int outstandingAmount;
  final int pendingAmount;
  final int payableAmount;
  final String paymentStatus;

  const InvoiceSummary({
    required this.id,
    required this.invoiceNumber,
    required this.apartmentId,
    required this.apartmentNumber,
    required this.period,
    required this.status,
    required this.issuedAt,
    required this.issuedBy,
    required this.dueDate,
    required this.totalAmount,
    required this.paidAmount,
    required this.outstandingAmount,
    required this.pendingAmount,
    required this.payableAmount,
    required this.paymentStatus,
  });

  bool get canPay => status == 'ISSUED' && payableAmount > 0;
  bool get isSettled =>
      paymentStatus == 'PAID' || paymentStatus == 'OVERPAID';

  factory InvoiceSummary.fromJson(Map<String, dynamic> json) {
    final issuerJson = json['issuedBy'] as Map<String, dynamic>?;
    return InvoiceSummary(
      id: json['id'].toString(),
      invoiceNumber: (json['invoiceNumber'] as String?) ?? '',
      apartmentId: json['apartmentId']?.toString(),
      apartmentNumber: json['apartmentNumber'] as String?,
      period: (json['period'] as String?) ?? '',
      status: (json['status'] as String?) ?? 'ISSUED',
      issuedAt: _parseOptionalDate(json['issuedAt']),
      issuedBy:
          issuerJson == null ? null : InvoiceIssuer.fromJson(issuerJson),
      dueDate: (json['dueDate'] as String?) ?? '',
      totalAmount: parseWholeMoney(json['totalAmount']),
      paidAmount: parseWholeMoney(json['paidAmount']),
      outstandingAmount: parseWholeMoney(json['outstandingAmount']),
      pendingAmount: parseWholeMoney(json['pendingAmount']),
      payableAmount: parseWholeMoney(json['payableAmount']),
      paymentStatus: (json['paymentStatus'] as String?) ?? 'UNPAID',
    );
  }
}

class InvoiceLine {
  final String id;
  final String feeCode;
  final String feeName;
  final String description;
  final String quantity;
  final String unit;
  final String unitPrice;
  final int amount;
  final String? utilityReadingId;

  const InvoiceLine({
    required this.id,
    required this.feeCode,
    required this.feeName,
    required this.description,
    required this.quantity,
    required this.unit,
    required this.unitPrice,
    required this.amount,
    required this.utilityReadingId,
  });

  factory InvoiceLine.fromJson(Map<String, dynamic> json) {
    return InvoiceLine(
      id: json['id'].toString(),
      feeCode: (json['feeCode'] as String?) ?? '',
      feeName: (json['feeName'] as String?) ?? '',
      description: (json['description'] as String?) ?? '',
      quantity: json['quantity'].toString(),
      unit: (json['unit'] as String?) ?? '',
      unitPrice: json['unitPrice'].toString(),
      amount: parseWholeMoney(json['amount']),
      utilityReadingId: json['utilityReadingId']?.toString(),
    );
  }
}

class InvoiceDetail extends InvoiceSummary {
  final List<InvoiceLine> lines;

  const InvoiceDetail({
    required super.id,
    required super.invoiceNumber,
    required super.apartmentId,
    required super.apartmentNumber,
    required super.period,
    required super.status,
    required super.issuedAt,
    required super.issuedBy,
    required super.dueDate,
    required super.totalAmount,
    required super.paidAmount,
    required super.outstandingAmount,
    required super.pendingAmount,
    required super.payableAmount,
    required super.paymentStatus,
    required this.lines,
  });

  factory InvoiceDetail.fromJson(Map<String, dynamic> json) {
    final summary = InvoiceSummary.fromJson(json);
    final rawLines = (json['lines'] as List<dynamic>?) ?? const [];
    return InvoiceDetail(
      id: summary.id,
      invoiceNumber: summary.invoiceNumber,
      apartmentId: summary.apartmentId,
      apartmentNumber: summary.apartmentNumber,
      period: summary.period,
      status: summary.status,
      issuedAt: summary.issuedAt,
      issuedBy: summary.issuedBy,
      dueDate: summary.dueDate,
      totalAmount: summary.totalAmount,
      paidAmount: summary.paidAmount,
      outstandingAmount: summary.outstandingAmount,
      pendingAmount: summary.pendingAmount,
      payableAmount: summary.payableAmount,
      paymentStatus: summary.paymentStatus,
      lines: rawLines
          .map((e) => InvoiceLine.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class PaymentAllocation {
  final String invoiceId;
  final String invoiceNumber;
  final String? apartmentId;
  final String? apartmentNumber;
  final String period;
  final int amount;

  const PaymentAllocation({
    required this.invoiceId,
    required this.invoiceNumber,
    required this.apartmentId,
    required this.apartmentNumber,
    required this.period,
    required this.amount,
  });

  factory PaymentAllocation.fromJson(Map<String, dynamic> json) {
    return PaymentAllocation(
      invoiceId: json['invoiceId'].toString(),
      invoiceNumber: (json['invoiceNumber'] as String?) ?? '',
      apartmentId: json['apartmentId']?.toString(),
      apartmentNumber: json['apartmentNumber'] as String?,
      period: (json['period'] as String?) ?? '',
      amount: parseWholeMoney(json['amount']),
    );
  }
}

class PaymentItem {
  final String id;
  final String reference;
  final String method;
  final String status;
  final int amount;
  final DateTime initiatedAt;
  final DateTime? expiresAt;
  final DateTime? confirmedAt;
  final String? providerReference;
  final String? failureReason;
  final List<PaymentAllocation> allocations;

  const PaymentItem({
    required this.id,
    required this.reference,
    required this.method,
    required this.status,
    required this.amount,
    required this.initiatedAt,
    required this.expiresAt,
    required this.confirmedAt,
    required this.providerReference,
    required this.failureReason,
    required this.allocations,
  });

  bool get isPending => status == 'PENDING';

  factory PaymentItem.fromJson(Map<String, dynamic> json) {
    final rawAllocs = (json['allocations'] as List<dynamic>?) ?? const [];
    return PaymentItem(
      id: json['id'].toString(),
      reference: (json['reference'] as String?) ?? '',
      method: (json['method'] as String?) ?? 'BANK_TRANSFER',
      status: (json['status'] as String?) ?? 'PENDING',
      amount: parseWholeMoney(json['amount']),
      initiatedAt: DateTime.parse(json['initiatedAt'] as String),
      expiresAt: _parseOptionalDate(json['expiresAt']),
      confirmedAt: _parseOptionalDate(json['confirmedAt']),
      providerReference: json['providerReference'] as String?,
      failureReason: json['failureReason'] as String?,
      allocations: rawAllocs
          .map((e) => PaymentAllocation.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

int parseWholeMoney(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.round();
  if (raw is String) {
    final cleaned = raw.trim();
    final direct = int.tryParse(cleaned);
    if (direct != null) return direct;
    final asDouble = double.tryParse(cleaned);
    if (asDouble != null) return asDouble.round();
  }
  return 0;
}

DateTime? _parseOptionalDate(Object? value) {
  if (value is! String || value.isEmpty) return null;
  return DateTime.tryParse(value);
}

String formatVnd(int amount) {
  final negative = amount < 0;
  final digits = amount.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final posFromRight = digits.length - i;
    if (i > 0 && posFromRight % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(digits[i]);
  }
  return '${negative ? '-' : ''}$buffer đ';
}

String formatDecimalDisplay(String raw) {
  final parsed = double.tryParse(raw);
  if (parsed == null) return raw;
  if (parsed == parsed.roundToDouble()) {
    return parsed.round().toString();
  }
  return raw.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
}

String formatPeriodLabel(String period) {
  final parts = period.split('-');
  if (parts.length == 2) {
    return 'Tháng ${parts[1]}/${parts[0]}';
  }
  return period;
}

String formatDateOnly(String dateOnly) {
  final parts = dateOnly.split('-');
  if (parts.length == 3) {
    return '${parts[2]}/${parts[1]}/${parts[0]}';
  }
  return dateOnly;
}

String formatBillingDateTime(DateTime dt) {
  final local = dt.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year} '
      '${two(local.hour)}:${two(local.minute)}';
}

String paymentMethodLabel(String method) {
  switch (method) {
    case 'BANK_TRANSFER':
      return 'Chuyển khoản ngân hàng';
    case 'CASH':
      return 'Tiền mặt tại BQL';
    default:
      return method;
  }
}

int _refSequence = 0;

String generatePaymentReference(String invoiceId) {
  _refSequence = (_refSequence + 1) % 1000;
  final ts = DateTime.now().millisecondsSinceEpoch;
  return 'BM_INV${invoiceId}_${ts}_$_refSequence';
}
