import 'billing_models.dart';

class FeeTypeItem {
  final String id;
  final String code;
  final String name;
  final String? description;
  final String unit;
  final String unitPrice;
  final String calculationMethod;
  final bool isRecurring;
  final bool isActive;

  const FeeTypeItem({
    required this.id,
    required this.code,
    required this.name,
    required this.description,
    required this.unit,
    required this.unitPrice,
    required this.calculationMethod,
    required this.isRecurring,
    required this.isActive,
  });

  factory FeeTypeItem.fromJson(Map<String, dynamic> json) {
    final currentRate = json['currentRate'] as Map<String, dynamic>?;
    return FeeTypeItem(
      id: json['id'].toString(),
      code: (json['code'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      description: json['description'] as String?,
      unit:
          (currentRate?['unit'] as String?) ?? (json['unit'] as String?) ?? '',
      unitPrice:
          currentRate?['unitPrice']?.toString() ??
          json['unitPrice']?.toString() ??
          '0',
      calculationMethod: (json['calculationMethod'] as String?) ?? '',
      isRecurring: (json['isRecurring'] as bool?) ?? true,
      isActive: json['status'] != null
          ? json['status'] == 'ACTIVE'
          : ((json['isActive'] as bool?) ?? true),
    );
  }
}

class MeterReadingItem {
  final String id;
  final String apartmentId;
  final String utilityType; // ELECTRICITY | WATER
  final String period;
  final String previousIndex;
  final String currentIndex;
  final String usage;
  final String unit;
  final String? unitPrice;
  final int? estimatedAmount;
  final String? readingDate;
  final String? note;

  const MeterReadingItem({
    required this.id,
    required this.apartmentId,
    required this.utilityType,
    required this.period,
    required this.previousIndex,
    required this.currentIndex,
    required this.usage,
    required this.unit,
    required this.unitPrice,
    required this.estimatedAmount,
    required this.readingDate,
    required this.note,
  });

  bool get isElectricity => utilityType == 'ELECTRICITY';

  String get utilityTypeLabel {
    switch (utilityType) {
      case 'ELECTRICITY':
        return 'Điện sinh hoạt';
      case 'WATER':
        return 'Nước sinh hoạt';
      default:
        return utilityType;
    }
  }

  String get formattedPeriod => formatPeriodLabel(period);

  int get resolvedEstimatedAmount {
    if (estimatedAmount != null) return estimatedAmount!;
    final u = double.tryParse(usage) ?? 0;
    final p = double.tryParse(unitPrice ?? '0') ?? 0;
    return (u * p).round();
  }

  factory MeterReadingItem.fromJson(Map<String, dynamic> json) {
    final charge = json['charge'] as Map<String, dynamic>?;
    final rawAmount = charge?['amount'] ?? json['estimatedAmount'];
    return MeterReadingItem(
      id: json['id'].toString(),
      apartmentId: json['apartmentId']?.toString() ?? '',
      utilityType: (json['utilityType'] as String?) ?? 'ELECTRICITY',
      period: (json['period'] as String?) ?? '',
      previousIndex:
          (json['previousReading'] ?? json['previousIndex'])?.toString() ?? '0',
      currentIndex:
          (json['currentReading'] ?? json['currentIndex'])?.toString() ?? '0',
      usage: (json['consumption'] ?? json['usage'])?.toString() ?? '0',
      unit:
          (json['unit'] as String?) ??
          ((json['utilityType'] == 'WATER') ? 'm³' : 'kWh'),
      unitPrice: (charge?['unitPrice'] ?? json['unitPrice'])?.toString(),
      estimatedAmount: rawAmount == null ? null : parseWholeMoney(rawAmount),
      readingDate: (json['recordedAt'] ?? json['readingDate']) as String?,
      note: json['note'] as String?,
    );
  }
}
