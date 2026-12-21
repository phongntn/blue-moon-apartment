class ApartmentSummary {
  final String id;
  final String apartmentNumber;
  final String? building;
  final int? floorNumber;
  final String? area;

  ApartmentSummary({
    required this.id,
    required this.apartmentNumber,
    this.building,
    this.floorNumber,
    this.area,
  });

  factory ApartmentSummary.fromJson(Map<String, dynamic> json) {
    final rawFloor = json['floorNumber'] ?? json['floor'];
    final rawArea = json['area'] ?? json['areaSqm'];
    return ApartmentSummary(
      id: json['id'].toString(),
      apartmentNumber: (json['apartmentNumber'] ?? '').toString(),
      building: json['building'] as String?,
      floorNumber: rawFloor is num
          ? rawFloor.toInt()
          : int.tryParse(rawFloor?.toString() ?? ''),
      area: rawArea?.toString(),
    );
  }
}

class ApartmentDetail extends ApartmentSummary {
  final int? bedroomCount;
  final String saleStatus;
  final String handoverStatus;

  ApartmentDetail({
    required super.id,
    required super.apartmentNumber,
    super.building,
    required int super.floorNumber,
    required String super.area,
    required this.bedroomCount,
    required this.saleStatus,
    required this.handoverStatus,
  });

  String get handoverStatusLabel => formatHandoverStatus(handoverStatus);
  String get saleStatusLabel => formatSaleStatus(saleStatus);

  factory ApartmentDetail.fromJson(Map<String, dynamic> json) {
    final rawFloor = json['floorNumber'] ?? json['floor'] ?? 0;
    final rawArea = json['area'] ?? json['areaSqm'] ?? '0';
    return ApartmentDetail(
      id: json['id'].toString(),
      apartmentNumber: (json['apartmentNumber'] ?? '').toString(),
      building: json['building'] as String?,
      floorNumber: rawFloor is num
          ? rawFloor.toInt()
          : (int.tryParse(rawFloor.toString()) ?? 0),
      area: rawArea.toString(),
      bedroomCount: (json['bedroomCount'] as num?)?.toInt(),
      saleStatus: (json['saleStatus'] as String?) ?? 'UNSOLD',
      handoverStatus: (json['handoverStatus'] as String?) ?? 'NOT_HANDED_OVER',
    );
  }
}

class Resident {
  final String id;
  final String fullName;
  final String? phoneNumber;
  final String? citizenId;
  final String? dateOfBirth;
  final String? gender;

  Resident({
    required this.id,
    required this.fullName,
    required this.phoneNumber,
    this.citizenId,
    this.dateOfBirth,
    this.gender,
  });

  factory Resident.fromJson(Map<String, dynamic> json) {
    return Resident(
      id: json['id'].toString(),
      fullName: (json['fullName'] as String?) ?? '',
      phoneNumber: json['phoneNumber'] as String?,
      citizenId: json['citizenId'] as String?,
      dateOfBirth: json['dateOfBirth'] as String?,
      gender: json['gender'] as String?,
    );
  }
}

class ResidencyItem {
  final String id;
  final String apartmentId;
  final String moveInDate;
  final String? moveOutDate;
  final String residencyType;
  final Resident? resident;

  ResidencyItem({
    required this.id,
    required this.apartmentId,
    required this.moveInDate,
    required this.moveOutDate,
    required this.residencyType,
    required this.resident,
  });

  bool get isCurrent => moveOutDate == null;

  String get residencyTypeLabel => formatResidencyType(residencyType);

  factory ResidencyItem.fromJson(Map<String, dynamic> json) {
    final residentJson = json['resident'] as Map<String, dynamic>?;
    return ResidencyItem(
      id: json['id'].toString(),
      apartmentId: json['apartmentId'].toString(),
      moveInDate: (json['moveInDate'] as String?) ?? '',
      moveOutDate: json['moveOutDate'] as String?,
      residencyType: (json['residencyType'] as String?) ?? '',
      resident: residentJson == null ? null : Resident.fromJson(residentJson),
    );
  }
}

const residencyTypes = ['PERMANENT', 'TEMPORARY', 'TENANT', 'OWNER_RESIDENT'];

String formatResidencyType(String type) {
  switch (type) {
    case 'PERMANENT':
      return 'Thường trú';
    case 'TEMPORARY':
      return 'Tạm trú';
    case 'OWNER_RESIDENT':
      return 'Chủ nhà';
    case 'OWNER':
      return 'Chủ hộ';
    case 'FAMILY_MEMBER':
      return 'Thành viên gia đình';
    case 'TENANT':
      return 'Khách thuê';
    default:
      return 'Loại khác';
  }
}

String formatHandoverStatus(String status) {
  switch (status) {
    case 'HANDED_OVER':
      return 'Đã bàn giao';
    case 'NOT_HANDED_OVER':
      return 'Chưa bàn giao';
    default:
      return status;
  }
}

String formatSaleStatus(String status) {
  switch (status) {
    case 'SOLD':
      return 'Đã bán';
    case 'UNSOLD':
      return 'Chưa bán';
    default:
      return status;
  }
}

class ApartmentStatusHistoryItem {
  final String id;
  final String changeType;
  final String previousStatus;
  final String newStatus;
  final DateTime changedAt;

  const ApartmentStatusHistoryItem({
    required this.id,
    required this.changeType,
    required this.previousStatus,
    required this.newStatus,
    required this.changedAt,
  });

  String get changeTypeLabel {
    switch (changeType) {
      case 'HANDOVER':
      case 'HANDOVER_STATUS':
        return 'Trạng thái bàn giao';
      case 'SALE':
      case 'SALE_STATUS':
        return 'Trạng thái mua bán';
      default:
        return changeType;
    }
  }

  String formatStatusLabel(String status) {
    if (status == 'HANDED_OVER' || status == 'NOT_HANDED_OVER') {
      return formatHandoverStatus(status);
    }
    if (status == 'SOLD' || status == 'UNSOLD') {
      return formatSaleStatus(status);
    }
    return status;
  }

  factory ApartmentStatusHistoryItem.fromJson(Map<String, dynamic> json) {
    return ApartmentStatusHistoryItem(
      id: json['id'].toString(),
      changeType: (json['changeType'] as String?) ?? '',
      previousStatus: (json['previousStatus'] as String?) ?? '',
      newStatus: (json['newStatus'] as String?) ?? '',
      changedAt:
          DateTime.tryParse(json['changedAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}
