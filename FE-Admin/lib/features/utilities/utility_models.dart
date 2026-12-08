class FeeRate {
  final String id;
  final String unit;
  final String unitPrice;
  final String effectiveFrom;
  final String? effectiveUntil;

  FeeRate({
    required this.id,
    required this.unit,
    required this.unitPrice,
    required this.effectiveFrom,
    required this.effectiveUntil,
  });

  factory FeeRate.fromJson(Map<String, dynamic> json) {
    return FeeRate(
      id: json['id'].toString(),
      unit: json['unit'] as String,
      unitPrice: json['unitPrice'].toString(),
      effectiveFrom: json['effectiveFrom'] as String,
      effectiveUntil: json['effectiveUntil'] as String?,
    );
  }
}

class FeeType {
  final String id;
  final String code;
  final String name;
  final String? description;
  final String status;
  final FeeRate? currentRate;
  final List<FeeRate> rates;

  FeeType({
    required this.id,
    required this.code,
    required this.name,
    required this.description,
    required this.status,
    required this.currentRate,
    required this.rates,
  });

  factory FeeType.fromJson(Map<String, dynamic> json) {
    final currentJson = json['currentRate'] as Map<String, dynamic>?;
    final rawRates = (json['rates'] as List<dynamic>?) ?? const [];
    return FeeType(
      id: json['id'].toString(),
      code: json['code'] as String,
      name: json['name'] as String,
      description: json['description'] as String?,
      status: json['status'] as String,
      currentRate: currentJson == null ? null : FeeRate.fromJson(currentJson),
      rates: rawRates
          .map((e) => FeeRate.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class UtilityCharge {
  final String feeRateId;
  final String unitPrice;
  final String amount;

  UtilityCharge({
    required this.feeRateId,
    required this.unitPrice,
    required this.amount,
  });

  factory UtilityCharge.fromJson(Map<String, dynamic> json) {
    return UtilityCharge(
      feeRateId: json['feeRateId'].toString(),
      unitPrice: json['unitPrice'].toString(),
      amount: json['amount'].toString(),
    );
  }
}

class UtilityReading {
  final String id;
  final String apartmentId;
  final String utilityType;
  final String period;
  final String unit;
  final String previousReading;
  final String currentReading;
  final String consumption;
  final String? note;
  final String recordedByDisplayName;
  final String recordedAt;
  final bool locked;
  final UtilityCharge? charge;

  UtilityReading({
    required this.id,
    required this.apartmentId,
    required this.utilityType,
    required this.period,
    required this.unit,
    required this.previousReading,
    required this.currentReading,
    required this.consumption,
    required this.note,
    required this.recordedByDisplayName,
    required this.recordedAt,
    required this.locked,
    required this.charge,
  });

  factory UtilityReading.fromJson(Map<String, dynamic> json) {
    final recordedBy = json['recordedBy'] as Map<String, dynamic>?;
    final chargeJson = json['charge'] as Map<String, dynamic>?;
    return UtilityReading(
      id: json['id'].toString(),
      apartmentId: json['apartmentId'].toString(),
      utilityType: json['utilityType'] as String,
      period: json['period'] as String,
      unit: json['unit'] as String,
      previousReading: json['previousReading'].toString(),
      currentReading: json['currentReading'].toString(),
      consumption: json['consumption'].toString(),
      note: json['note'] as String?,
      recordedByDisplayName:
          (recordedBy?['displayName'] as String?) ?? '-',
      recordedAt: json['recordedAt'] as String,
      locked: (json['locked'] as bool?) ?? false,
      charge: chargeJson == null ? null : UtilityCharge.fromJson(chargeJson),
    );
  }
}
