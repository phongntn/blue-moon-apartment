class InvoiceLine {
  final String? id;
  final String feeCode;
  final String? feeName;
  final String description;
  final String quantity;
  final String unit;
  final String unitPrice;
  final String amount;
  final String? utilityReadingId;

  InvoiceLine({
    this.id,
    required this.feeCode,
    this.feeName,
    required this.description,
    required this.quantity,
    required this.unit,
    required this.unitPrice,
    required this.amount,
    this.utilityReadingId,
  });

  factory InvoiceLine.fromJson(Map<String, dynamic> json) {
    return InvoiceLine(
      id: json['id']?.toString(),
      feeCode: json['feeCode'] as String,
      feeName: json['feeName'] as String?,
      description: json['description'] as String,
      quantity: json['quantity'].toString(),
      unit: json['unit'] as String,
      unitPrice: json['unitPrice'].toString(),
      amount: json['amount'].toString(),
      utilityReadingId: json['utilityReadingId']?.toString(),
    );
  }
}

class InvoiceMissingItem {
  final String feeCode;
  final String reason;

  InvoiceMissingItem({required this.feeCode, required this.reason});

  factory InvoiceMissingItem.fromJson(Map<String, dynamic> json) {
    return InvoiceMissingItem(
      feeCode: json['feeCode'] as String,
      reason: json['reason'] as String,
    );
  }
}

class InvoicePreview {
  final String apartmentId;
  final String apartmentNumber;
  final String period;
  final String invoiceNumber;
  final String? issuedInvoiceId;
  final bool issuable;
  final List<InvoiceMissingItem> missing;
  final List<InvoiceLine> lines;
  final String totalAmount;

  InvoicePreview({
    required this.apartmentId,
    required this.apartmentNumber,
    required this.period,
    required this.invoiceNumber,
    required this.issuedInvoiceId,
    required this.issuable,
    required this.missing,
    required this.lines,
    required this.totalAmount,
  });

  factory InvoicePreview.fromJson(Map<String, dynamic> json) {
    final rawMissing = (json['missing'] as List<dynamic>?) ?? const [];
    final rawLines = (json['lines'] as List<dynamic>?) ?? const [];
    return InvoicePreview(
      apartmentId: json['apartmentId'].toString(),
      apartmentNumber: json['apartmentNumber'] as String,
      period: json['period'] as String,
      invoiceNumber: json['invoiceNumber'] as String,
      issuedInvoiceId: json['issuedInvoiceId']?.toString(),
      issuable: (json['issuable'] as bool?) ?? false,
      missing: rawMissing
          .map((e) => InvoiceMissingItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      lines: rawLines
          .map((e) => InvoiceLine.fromJson(e as Map<String, dynamic>))
          .toList(),
      totalAmount: json['totalAmount'].toString(),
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
  final String? issuedAt;
  final String? issuedByName;
  final String dueDate;
  final String totalAmount;
  final String paidAmount;
  final String outstandingAmount;
  final String pendingAmount;
  final String payableAmount;
  final String paymentStatus;

  InvoiceSummary({
    required this.id,
    required this.invoiceNumber,
    required this.apartmentId,
    required this.apartmentNumber,
    required this.period,
    required this.status,
    required this.issuedAt,
    required this.issuedByName,
    required this.dueDate,
    required this.totalAmount,
    required this.paidAmount,
    required this.outstandingAmount,
    required this.pendingAmount,
    required this.payableAmount,
    required this.paymentStatus,
  });

  factory InvoiceSummary.fromJson(Map<String, dynamic> json) {
    final issuedBy = json['issuedBy'] as Map<String, dynamic>?;
    return InvoiceSummary(
      id: json['id'].toString(),
      invoiceNumber: json['invoiceNumber'] as String,
      apartmentId: json['apartmentId']?.toString(),
      apartmentNumber: json['apartmentNumber'] as String?,
      period: json['period'] as String,
      status: json['status'] as String,
      issuedAt: json['issuedAt'] as String?,
      issuedByName: issuedBy?['displayName'] as String?,
      dueDate: json['dueDate'] as String,
      totalAmount: json['totalAmount'].toString(),
      paidAmount: json['paidAmount'].toString(),
      outstandingAmount: json['outstandingAmount'].toString(),
      pendingAmount: json['pendingAmount'].toString(),
      payableAmount: json['payableAmount'].toString(),
      paymentStatus: json['paymentStatus'] as String,
    );
  }
}

class InvoiceDetail extends InvoiceSummary {
  final List<InvoiceLine> lines;

  InvoiceDetail({
    required super.id,
    required super.invoiceNumber,
    required super.apartmentId,
    required super.apartmentNumber,
    required super.period,
    required super.status,
    required super.issuedAt,
    required super.issuedByName,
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
    final base = InvoiceSummary.fromJson(json);
    final rawLines = (json['lines'] as List<dynamic>?) ?? const [];
    return InvoiceDetail(
      id: base.id,
      invoiceNumber: base.invoiceNumber,
      apartmentId: base.apartmentId,
      apartmentNumber: base.apartmentNumber,
      period: base.period,
      status: base.status,
      issuedAt: base.issuedAt,
      issuedByName: base.issuedByName,
      dueDate: base.dueDate,
      totalAmount: base.totalAmount,
      paidAmount: base.paidAmount,
      outstandingAmount: base.outstandingAmount,
      pendingAmount: base.pendingAmount,
      payableAmount: base.payableAmount,
      paymentStatus: base.paymentStatus,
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
  final String amount;

  PaymentAllocation({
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
      invoiceNumber: json['invoiceNumber'] as String,
      apartmentId: json['apartmentId']?.toString(),
      apartmentNumber: json['apartmentNumber'] as String?,
      period: json['period'] as String,
      amount: json['amount'].toString(),
    );
  }
}

class PaymentRecord {
  final String id;
  final String reference;
  final String method;
  final String status;
  final String amount;
  final String? initiatedByName;
  final String initiatedAt;
  final String? expiresAt;
  final String? confirmedAt;
  final String? providerReference;
  final String? failureReason;
  final String? resolvedByName;
  final List<PaymentAllocation> allocations;

  PaymentRecord({
    required this.id,
    required this.reference,
    required this.method,
    required this.status,
    required this.amount,
    required this.initiatedByName,
    required this.initiatedAt,
    required this.expiresAt,
    required this.confirmedAt,
    required this.providerReference,
    required this.failureReason,
    required this.resolvedByName,
    required this.allocations,
  });

  factory PaymentRecord.fromJson(Map<String, dynamic> json) {
    final initBy = json['initiatedBy'] as Map<String, dynamic>?;
    final resBy = json['resolvedBy'] as Map<String, dynamic>?;
    final rawAllocs = (json['allocations'] as List<dynamic>?) ?? const [];
    return PaymentRecord(
      id: json['id'].toString(),
      reference: json['reference'] as String,
      method: json['method'] as String,
      status: json['status'] as String,
      amount: json['amount'].toString(),
      initiatedByName: initBy?['displayName'] as String?,
      initiatedAt: json['initiatedAt'] as String,
      expiresAt: json['expiresAt'] as String?,
      confirmedAt: json['confirmedAt'] as String?,
      providerReference: json['providerReference'] as String?,
      failureReason: json['failureReason'] as String?,
      resolvedByName: resBy?['displayName'] as String?,
      allocations: rawAllocs
          .map((e) => PaymentAllocation.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
