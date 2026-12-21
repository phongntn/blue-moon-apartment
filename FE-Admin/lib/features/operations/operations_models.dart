class RequestCategory {
  final String id;
  final String code;
  final String name;
  final String? description;

  RequestCategory({
    required this.id,
    required this.code,
    required this.name,
    this.description,
  });

  factory RequestCategory.fromJson(Map<String, dynamic> json) {
    return RequestCategory(
      id: json['id'].toString(),
      code: json['code'] as String,
      name: json['name'] as String,
      description: json['description'] as String?,
    );
  }
}

class ServiceRequestHistoryItem {
  final String id;
  final String action;
  final String? previousStatus;
  final String? newStatus;
  final String? content;
  final String recordedAt;
  final String recordedByName;
  final String recordedByRole;

  ServiceRequestHistoryItem({
    required this.id,
    required this.action,
    required this.previousStatus,
    required this.newStatus,
    required this.content,
    required this.recordedAt,
    required this.recordedByName,
    required this.recordedByRole,
  });

  factory ServiceRequestHistoryItem.fromJson(Map<String, dynamic> json) {
    final by = json['recordedBy'] as Map<String, dynamic>?;
    return ServiceRequestHistoryItem(
      id: json['id'].toString(),
      action: json['action'] as String,
      previousStatus: json['previousStatus'] as String?,
      newStatus: json['newStatus'] as String?,
      content: json['content'] as String?,
      recordedAt: json['recordedAt'] as String,
      recordedByName: (by?['displayName'] as String?) ?? '-',
      recordedByRole: (by?['role'] as String?) ?? '',
    );
  }
}

class ServiceRequestSummary {
  final String id;
  final String requestNumber;
  final String title;
  final String status;
  final String categoryId;
  final String categoryName;
  final String? apartmentId;
  final String? apartmentNumber;
  final String submittedByName;
  final String submittedAt;
  final String lastUpdatedAt;
  final String? closedAt;

  ServiceRequestSummary({
    required this.id,
    required this.requestNumber,
    required this.title,
    required this.status,
    required this.categoryId,
    required this.categoryName,
    required this.apartmentId,
    required this.apartmentNumber,
    required this.submittedByName,
    required this.submittedAt,
    required this.lastUpdatedAt,
    required this.closedAt,
  });

  factory ServiceRequestSummary.fromJson(Map<String, dynamic> json) {
    final cat = json['category'] as Map<String, dynamic>?;
    final sub = json['submittedBy'] as Map<String, dynamic>?;
    return ServiceRequestSummary(
      id: json['id'].toString(),
      requestNumber: json['requestNumber'] as String,
      title: json['title'] as String,
      status: json['status'] as String,
      categoryId: (cat?['id'] ?? '').toString(),
      categoryName: (cat?['name'] as String?) ?? '-',
      apartmentId: json['apartmentId']?.toString(),
      apartmentNumber: json['apartmentNumber'] as String?,
      submittedByName: (sub?['displayName'] as String?) ?? '-',
      submittedAt: json['submittedAt'] as String,
      lastUpdatedAt: json['lastUpdatedAt'] as String,
      closedAt: json['closedAt'] as String?,
    );
  }
}

class ServiceRequestDetail extends ServiceRequestSummary {
  final String description;
  final List<ServiceRequestHistoryItem> history;

  ServiceRequestDetail({
    required super.id,
    required super.requestNumber,
    required super.title,
    required super.status,
    required super.categoryId,
    required super.categoryName,
    required super.apartmentId,
    required super.apartmentNumber,
    required super.submittedByName,
    required super.submittedAt,
    required super.lastUpdatedAt,
    required super.closedAt,
    required this.description,
    required this.history,
  });

  factory ServiceRequestDetail.fromJson(Map<String, dynamic> json) {
    final base = ServiceRequestSummary.fromJson(json);
    final rawHist = (json['history'] as List<dynamic>?) ?? const [];
    return ServiceRequestDetail(
      id: base.id,
      requestNumber: base.requestNumber,
      title: base.title,
      status: base.status,
      categoryId: base.categoryId,
      categoryName: base.categoryName,
      apartmentId: base.apartmentId,
      apartmentNumber: base.apartmentNumber,
      submittedByName: base.submittedByName,
      submittedAt: base.submittedAt,
      lastUpdatedAt: base.lastUpdatedAt,
      closedAt: base.closedAt,
      description: (json['description'] as String?) ?? '',
      history: rawHist
          .map((e) =>
              ServiceRequestHistoryItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class AnnouncementApartment {
  final String id;
  final String apartmentNumber;

  AnnouncementApartment({required this.id, required this.apartmentNumber});

  factory AnnouncementApartment.fromJson(Map<String, dynamic> json) {
    return AnnouncementApartment(
      id: json['id'].toString(),
      apartmentNumber: json['apartmentNumber'] as String,
    );
  }
}

class AnnouncementItem {
  final String id;
  final String title;
  final String content;
  final String status;
  final String audience;
  final List<AnnouncementApartment> apartments;
  final String createdAt;
  final String? publishedAt;
  final String? publishedByName;
  final String? expiresAt;

  AnnouncementItem({
    required this.id,
    required this.title,
    required this.content,
    required this.status,
    required this.audience,
    required this.apartments,
    required this.createdAt,
    required this.publishedAt,
    required this.publishedByName,
    required this.expiresAt,
  });

  factory AnnouncementItem.fromJson(Map<String, dynamic> json) {
    final rawApts = (json['apartments'] as List<dynamic>?) ?? const [];
    final pubBy = json['publishedBy'] as Map<String, dynamic>?;
    return AnnouncementItem(
      id: json['id'].toString(),
      title: json['title'] as String,
      content: json['content'] as String,
      status: json['status'] as String,
      audience: json['audience'] as String,
      apartments: rawApts
          .map((e) => AnnouncementApartment.fromJson(e as Map<String, dynamic>))
          .toList(),
      createdAt: json['createdAt'] as String,
      publishedAt: json['publishedAt'] as String?,
      publishedByName: pubBy?['displayName'] as String?,
      expiresAt: json['expiresAt'] as String?,
    );
  }
}

class FacilityStatusChange {
  final String id;
  final String? previousStatus;
  final String newStatus;
  final String changedAt;
  final String? note;
  final String changedByName;

  FacilityStatusChange({
    required this.id,
    required this.previousStatus,
    required this.newStatus,
    required this.changedAt,
    required this.note,
    required this.changedByName,
  });

  factory FacilityStatusChange.fromJson(Map<String, dynamic> json) {
    final by = json['changedBy'] as Map<String, dynamic>?;
    return FacilityStatusChange(
      id: json['id'].toString(),
      previousStatus: json['previousStatus'] as String?,
      newStatus: json['newStatus'] as String,
      changedAt: json['changedAt'] as String,
      note: json['note'] as String?,
      changedByName: (by?['displayName'] as String?) ?? '-',
    );
  }
}

class FacilityItem {
  final String id;
  final String code;
  final String name;
  final String type;
  final String location;
  final String status;
  final String? installedOn;
  final String? statusChangedAt;
  final FacilityStatusChange? lastChange;
  final List<FacilityStatusChange> history;

  FacilityItem({
    required this.id,
    required this.code,
    required this.name,
    required this.type,
    required this.location,
    required this.status,
    required this.installedOn,
    required this.statusChangedAt,
    required this.lastChange,
    required this.history,
  });

  factory FacilityItem.fromJson(Map<String, dynamic> json) {
    final last = json['lastChange'] as Map<String, dynamic>?;
    final rawHist = (json['history'] as List<dynamic>?) ?? const [];
    return FacilityItem(
      id: json['id'].toString(),
      code: json['code'] as String,
      name: json['name'] as String,
      type: json['type'] as String,
      location: json['location'] as String,
      status: json['status'] as String,
      installedOn: json['installedOn'] as String?,
      statusChangedAt: json['statusChangedAt'] as String?,
      lastChange: last == null ? null : FacilityStatusChange.fromJson(last),
      history: rawHist
          .map((e) => FacilityStatusChange.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class MonthlyPass {
  final String id;
  final String passNumber;
  final String validFrom;
  final String validUntil;
  final String status;

  MonthlyPass({
    required this.id,
    required this.passNumber,
    required this.validFrom,
    required this.validUntil,
    required this.status,
  });

  factory MonthlyPass.fromJson(Map<String, dynamic> json) {
    return MonthlyPass(
      id: json['id'].toString(),
      passNumber: json['passNumber'] as String,
      validFrom: json['validFrom'] as String,
      validUntil: json['validUntil'] as String,
      status: json['status'] as String,
    );
  }
}

String formatVietnamesePlate(String plate) {
  final match = RegExp(r'^(\d{2}[A-Z])(\d{3})(\d{2})$').firstMatch(plate);
  return match == null ? plate : '${match[1]}-${match[2]}.${match[3]}';
}

class ParkingRegistration {
  final String id;
  final String status;
  final String apartmentId;
  final String apartmentNumber;
  final String licensePlate;
  final String vehicleType;
  final String? brand;
  final String? color;
  final String requestedStartDate;
  final String submittedAt;
  final String? reviewNote;
  final List<MonthlyPass> monthlyPasses;

  ParkingRegistration({
    required this.id,
    required this.status,
    required this.apartmentId,
    required this.apartmentNumber,
    required this.licensePlate,
    required this.vehicleType,
    required this.brand,
    required this.color,
    required this.requestedStartDate,
    required this.submittedAt,
    required this.reviewNote,
    required this.monthlyPasses,
  });

  factory ParkingRegistration.fromJson(Map<String, dynamic> json) {
    final v = (json['vehicle'] as Map<String, dynamic>?) ?? const {};
    final rawPasses = (json['monthlyPasses'] as List<dynamic>?) ?? const [];
    return ParkingRegistration(
      id: json['id'].toString(),
      status: json['status'] as String,
      apartmentId: json['apartmentId'].toString(),
      apartmentNumber: json['apartmentNumber'] as String,
      licensePlate: formatVietnamesePlate((v['licensePlate'] as String?) ?? '-'),
      vehicleType: (v['vehicleType'] as String?) ?? '-',
      brand: v['brand'] as String?,
      color: v['color'] as String?,
      requestedStartDate: json['requestedStartDate'] as String,
      submittedAt: json['submittedAt'] as String,
      reviewNote: json['reviewNote'] as String?,
      monthlyPasses: rawPasses
          .map((e) => MonthlyPass.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class ParkingArea {
  final String id;
  final String code;
  final String name;
  final String floor;
  final String vehicleType;
  final String status;
  final int capacity;
  final int occupied;
  final int available;

  ParkingArea({
    required this.id,
    required this.code,
    required this.name,
    required this.floor,
    required this.vehicleType,
    required this.status,
    required this.capacity,
    required this.occupied,
    required this.available,
  });

  factory ParkingArea.fromJson(Map<String, dynamic> json) {
    return ParkingArea(
      id: json['id'].toString(),
      code: json['code'] as String,
      name: json['name'] as String,
      floor: json['floor'] as String,
      vehicleType: json['vehicleType'] as String,
      status: json['status'] as String,
      capacity: (json['capacity'] as num).toInt(),
      occupied: (json['occupied'] as num).toInt(),
      available: (json['available'] as num).toInt(),
    );
  }
}

enum MapParkingStatus {
  unrecorded('Chưa ghi nhận xe'),
  occupied('Có xe'),
  outOfService('Tạm ngừng');

  const MapParkingStatus(this.label);

  final String label;
}

class MapParkingSpace {
  final String code;
  final MapParkingStatus status;
  final String? licensePlate;
  final MapParkingSession? session;

  MapParkingSpace.fromJson(Map<String, dynamic> json)
    : code = json['code'] as String,
      status = switch (json['status']) {
        'OCCUPIED' => MapParkingStatus.occupied,
        'UNRECORDED' => MapParkingStatus.unrecorded,
        _ => MapParkingStatus.outOfService,
      },
      licensePlate = json['licensePlate'] == null
          ? null
          : formatVietnamesePlate(json['licensePlate'] as String),
      session = json['session'] is Map<String, dynamic>
          ? MapParkingSession.fromJson(json['session'] as Map<String, dynamic>)
          : null;
}

class MapParkingSession {
  final String id;
  final String? brand;
  final String? color;
  final String ticketName;
  final DateTime? entryTime;
  final String? checkedInBy;
  final String? apartmentNumber;
  final String? registeredBy;
  final String? passNumber;
  final DateTime? passValidFrom;
  final DateTime? passValidUntil;
  final String? passStatus;

  MapParkingSession({
    required this.id,
    required this.brand,
    required this.color,
    required this.ticketName,
    required this.entryTime,
    required this.checkedInBy,
    required this.apartmentNumber,
    required this.registeredBy,
    required this.passNumber,
    required this.passValidFrom,
    required this.passValidUntil,
    required this.passStatus,
  });

  factory MapParkingSession.fromJson(Map<String, dynamic> json) {
    final ticket = json['ticket'] as Map<String, dynamic>?;
    final registration = json['registration'] as Map<String, dynamic>?;
    final pass = json['monthlyPass'] as Map<String, dynamic>?;
    return MapParkingSession(
      id: json['id'].toString(),
      brand: json['brand'] as String?,
      color: json['color'] as String?,
      ticketName: (ticket?['name'] ?? ticket?['code'] ?? 'Chưa rõ') as String,
      entryTime: DateTime.tryParse(json['entryTime'] as String? ?? ''),
      checkedInBy: json['checkedInBy'] as String?,
      apartmentNumber: registration?['apartmentNumber'] as String?,
      registeredBy: registration?['registeredBy'] as String?,
      passNumber: pass?['passNumber'] as String?,
      passValidFrom: DateTime.tryParse(pass?['validFrom'] as String? ?? ''),
      passValidUntil: DateTime.tryParse(pass?['validUntil'] as String? ?? ''),
      passStatus: pass?['status'] as String?,
    );
  }
}

class MapBasement {
  final String floor;
  final int capacity;
  final String status;
  final int occupied;
  final int unassigned;
  final List<MapParkingSpace> spaces;

  MapBasement.fromJson(Map<String, dynamic> json)
    : floor = json['floor'] as String,
      capacity = json['capacity'] as int,
      status = json['status'] as String,
      occupied = json['occupied'] as int,
      unassigned = json['unassigned'] as int,
      spaces = (json['spaces'] as List)
          .cast<Map<String, dynamic>>()
          .map(MapParkingSpace.fromJson)
          .toList();
}

class ParkingSession {
  final String id;
  final String licensePlate;
  final String vehicleType;
  final String areaCode;
  final String? spaceCode;
  final String ticketCode;
  final String entryTime;
  final String? exitTime;
  final String? fee;
  final String? collectedAmount;
  final String? receiptNumber;

  ParkingSession({
    required this.id,
    required this.licensePlate,
    required this.vehicleType,
    required this.areaCode,
    required this.spaceCode,
    required this.ticketCode,
    required this.entryTime,
    required this.exitTime,
    required this.fee,
    required this.collectedAmount,
    required this.receiptNumber,
  });

  factory ParkingSession.fromJson(Map<String, dynamic> json) {
    final t = json['ticket'] as Map<String, dynamic>?;
    return ParkingSession(
      id: json['id'].toString(),
      licensePlate: formatVietnamesePlate(json['licensePlate'] as String),
      vehicleType: json['vehicleType'] as String,
      areaCode: json['areaCode'] as String,
      spaceCode: json['spaceCode'] as String?,
      ticketCode: (t?['code'] as String?) ?? '-',
      entryTime: json['entryTime'] as String,
      exitTime: json['exitTime'] as String?,
      fee: json['fee']?.toString(),
      collectedAmount: json['collectedAmount']?.toString(),
      receiptNumber: json['receiptNumber'] as String?,
    );
  }
}
