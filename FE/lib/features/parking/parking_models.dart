String formatVietnamesePlate(String plate) {
  final match = RegExp(r'^(\d{2}[A-Z])(\d{3})(\d{2})$').firstMatch(plate);
  return match == null ? plate : '${match[1]}-${match[2]}.${match[3]}';
}

class ParkingVehicle {
  final String licensePlate;
  final String vehicleType; // CAR | MOTORBIKE
  final String? brand;
  final String? color;

  const ParkingVehicle({
    required this.licensePlate,
    required this.vehicleType,
    this.brand,
    this.color,
  });

  String get vehicleTypeLabel => vehicleType == 'CAR' ? 'Ô tô' : 'Xe máy';

  factory ParkingVehicle.fromJson(Map<String, dynamic> json) {
    return ParkingVehicle(
      licensePlate: formatVietnamesePlate((json['licensePlate'] as String?) ?? ''),
      vehicleType: (json['vehicleType'] as String?) ?? 'MOTORBIKE',
      brand: json['brand'] as String?,
      color: json['color'] as String?,
    );
  }
}

class MonthlyPass {
  final String id;
  final String passNumber;
  final String validFrom;
  final String validUntil;
  final String status; // ACTIVE | SUSPENDED | CANCELLED

  const MonthlyPass({
    required this.id,
    required this.passNumber,
    required this.validFrom,
    required this.validUntil,
    required this.status,
  });

  String get statusLabel {
    switch (status) {
      case 'ACTIVE':
        return 'Đang hiệu lực';
      case 'SUSPENDED':
        return 'Tạm khóa';
      case 'CANCELLED':
        return 'Đã hủy';
      default:
        return status;
    }
  }

  factory MonthlyPass.fromJson(Map<String, dynamic> json) {
    return MonthlyPass(
      id: json['id'].toString(),
      passNumber: (json['passNumber'] as String?) ?? '',
      validFrom: (json['validFrom'] as String?) ?? '',
      validUntil: (json['validUntil'] as String?) ?? '',
      status: (json['status'] as String?) ?? 'ACTIVE',
    );
  }
}

class ParkingRegistration {
  final String id;
  final String status; // PENDING | APPROVED | REJECTED | CANCELLED | ENDED
  final String apartmentId;
  final String apartmentNumber;
  final ParkingVehicle vehicle;
  final String requestedStartDate;
  final DateTime submittedAt;
  final DateTime? reviewedAt;
  final String? reviewNote;
  final List<MonthlyPass> monthlyPasses;

  const ParkingRegistration({
    required this.id,
    required this.status,
    required this.apartmentId,
    required this.apartmentNumber,
    required this.vehicle,
    required this.requestedStartDate,
    required this.submittedAt,
    this.reviewedAt,
    this.reviewNote,
    this.monthlyPasses = const [],
  });

  String get statusLabel {
    switch (status) {
      case 'PENDING':
        return 'Chờ duyệt';
      case 'APPROVED':
        return 'Đã duyệt';
      case 'REJECTED':
        return 'Từ chối';
      case 'CANCELLED':
        return 'Đã hủy';
      case 'ENDED':
        return 'Đã kết thúc';
      default:
        return status;
    }
  }

  factory ParkingRegistration.fromJson(Map<String, dynamic> json) {
    final vehicleJson = json['vehicle'] as Map<String, dynamic>?;
    final rawPasses = json['monthlyPasses'] as List<dynamic>?;

    return ParkingRegistration(
      id: json['id'].toString(),
      status: (json['status'] as String?) ?? 'PENDING',
      apartmentId: json['apartmentId'].toString(),
      apartmentNumber: (json['apartmentNumber'] as String?) ?? '',
      vehicle: vehicleJson != null
          ? ParkingVehicle.fromJson(vehicleJson)
          : const ParkingVehicle(licensePlate: '', vehicleType: 'MOTORBIKE'),
      requestedStartDate: (json['requestedStartDate'] as String?) ?? '',
      submittedAt:
          DateTime.tryParse(json['submittedAt']?.toString() ?? '') ??
          DateTime.now(),
      reviewedAt: json['reviewedAt'] != null
          ? DateTime.tryParse(json['reviewedAt'].toString())
          : null,
      reviewNote: json['reviewNote'] as String?,
      monthlyPasses: rawPasses == null
          ? const []
          : rawPasses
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
  final String vehicleType; // CAR | MOTORBIKE
  final String status; // ACTIVE | CLOSED | MAINTENANCE
  final int capacity;
  final int occupied;
  final int available;

  const ParkingArea({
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

  String get vehicleTypeLabel =>
      vehicleType == 'CAR' ? 'Khu Ô tô' : 'Khu Xe máy';

  String get statusLabel {
    switch (status) {
      case 'ACTIVE':
        return 'Đang hoạt động';
      case 'CLOSED':
        return 'Tạm đóng';
      case 'MAINTENANCE':
        return 'Bảo trì';
      default:
        return status;
    }
  }

  factory ParkingArea.fromJson(Map<String, dynamic> json) {
    return ParkingArea(
      id: json['id'].toString(),
      code: (json['code'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      floor: (json['floor'] as String?) ?? '',
      vehicleType: (json['vehicleType'] as String?) ?? 'MOTORBIKE',
      status: (json['status'] as String?) ?? 'ACTIVE',
      capacity: (json['capacity'] as num?)?.toInt() ?? 0,
      occupied: (json['occupied'] as num?)?.toInt() ?? 0,
      available: (json['available'] as num?)?.toInt() ?? 0,
    );
  }
}
