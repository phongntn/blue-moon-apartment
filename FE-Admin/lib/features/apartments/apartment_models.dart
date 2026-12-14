class ApartmentSummary {
  final String id;
  final String apartmentNumber;
  final int floorNumber;
  final String area;

  ApartmentSummary({
    required this.id,
    required this.apartmentNumber,
    required this.floorNumber,
    required this.area,
  });

  factory ApartmentSummary.fromJson(Map<String, dynamic> json) {
    return ApartmentSummary(
      id: json['id'].toString(),
      apartmentNumber: json['apartmentNumber'] as String,
      floorNumber: (json['floorNumber'] as num).toInt(),
      area: json['area'].toString(),
    );
  }
}

class CurrentOwnership {
  final String assignmentId;
  final String homeownerAccountId;

  CurrentOwnership({
    required this.assignmentId,
    required this.homeownerAccountId,
  });

  factory CurrentOwnership.fromJson(Map<String, dynamic> json) {
    return CurrentOwnership(
      assignmentId: json['assignmentId'].toString(),
      homeownerAccountId: json['homeownerAccountId'].toString(),
    );
  }
}

class ApartmentDetail extends ApartmentSummary {
  final int? bedroomCount;
  final String saleStatus;
  final String handoverStatus;
  final CurrentOwnership? currentOwnership;

  ApartmentDetail({
    required super.id,
    required super.apartmentNumber,
    required super.floorNumber,
    required super.area,
    required this.bedroomCount,
    required this.saleStatus,
    required this.handoverStatus,
    required this.currentOwnership,
  });

  factory ApartmentDetail.fromJson(Map<String, dynamic> json) {
    final ownerJson = json['currentOwnership'] as Map<String, dynamic>?;
    return ApartmentDetail(
      id: json['id'].toString(),
      apartmentNumber: json['apartmentNumber'] as String,
      floorNumber: (json['floorNumber'] as num).toInt(),
      area: json['area'].toString(),
      bedroomCount: (json['bedroomCount'] as num?)?.toInt(),
      saleStatus: json['saleStatus'] as String,
      handoverStatus: json['handoverStatus'] as String,
      currentOwnership:
          ownerJson == null ? null : CurrentOwnership.fromJson(ownerJson),
    );
  }
}

class Resident {
  final String id;
  final String fullName;
  final String? phoneNumber;

  Resident({
    required this.id,
    required this.fullName,
    required this.phoneNumber,
  });

  factory Resident.fromJson(Map<String, dynamic> json) {
    return Resident(
      id: json['id'].toString(),
      fullName: json['fullName'] as String,
      phoneNumber: json['phoneNumber'] as String?,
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

  factory ResidencyItem.fromJson(Map<String, dynamic> json) {
    final residentJson = json['resident'] as Map<String, dynamic>?;
    return ResidencyItem(
      id: json['id'].toString(),
      apartmentId: json['apartmentId'].toString(),
      moveInDate: json['moveInDate'] as String,
      moveOutDate: json['moveOutDate'] as String?,
      residencyType: json['residencyType'] as String,
      resident: residentJson == null ? null : Resident.fromJson(residentJson),
    );
  }
}

class ApartmentStatusHistoryEntry {
  final String id;
  final String changeType;
  final String? previousStatus;
  final String newStatus;
  final String changedAt;

  ApartmentStatusHistoryEntry({
    required this.id,
    required this.changeType,
    required this.previousStatus,
    required this.newStatus,
    required this.changedAt,
  });

  factory ApartmentStatusHistoryEntry.fromJson(Map<String, dynamic> json) {
    return ApartmentStatusHistoryEntry(
      id: json['id'].toString(),
      changeType: json['changeType'] as String,
      previousStatus: json['previousStatus'] as String?,
      newStatus: json['newStatus'] as String,
      changedAt: json['changedAt'] as String,
    );
  }
}

class AccountLookupItem {
  final String id;
  final String username;
  final String displayName;
  final String role;
  final String status;

  AccountLookupItem({
    required this.id,
    required this.username,
    required this.displayName,
    required this.role,
    required this.status,
  });

  factory AccountLookupItem.fromJson(Map<String, dynamic> json) {
    return AccountLookupItem(
      id: json['id'].toString(),
      username: json['username'] as String,
      displayName: json['displayName'] as String,
      role: json['role'] as String,
      status: json['status'] as String,
    );
  }
}
