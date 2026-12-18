import '../apartment_models.dart';

class MapApartment {
  final int slot;
  final ApartmentSummary summary;
  final String? ownerName;

  MapApartment.fromJson(Map<String, dynamic> json)
    : slot = json['slot'] as int,
      summary = ApartmentSummary.fromJson(json),
      ownerName = json['ownerName'] as String?;

  String get ownerLabel => ownerName ?? 'Chưa có chủ';
}

enum MapDeviceType {
  elevator('ELEVATOR', 'Thang máy'),
  camera('CAMERA', 'Camera'),
  bell('FIRE_SAFETY', 'Chuông báo cháy');

  const MapDeviceType(this.code, this.label);

  final String code;
  final String label;
}

class MapFireEvent {
  final String reference;
  final String detectedAt;
  final bool simulated;

  MapFireEvent.fromJson(Map<String, dynamic> json)
    : reference = json['reference'] as String,
      detectedAt = json['detectedAt'] as String,
      simulated = json['simulated'] as bool;
}

class MapDevice {
  final int slot;
  final MapDeviceType type;
  final String code;
  final String name;
  final String location;
  final String status;
  final String? installedOn;
  final String? statusChangedAt;
  final String? statusNote;
  final MapFireEvent? fireEvent;

  MapDevice.fromJson(Map<String, dynamic> json)
    : slot = json['slot'] as int,
      type = MapDeviceType.values.firstWhere(
        (type) => type.code == json['type'],
      ),
      code = json['code'] as String,
      name = json['name'] as String,
      location = json['location'] as String,
      status = json['status'] as String,
      installedOn = json['installedOn'] as String?,
      statusChangedAt = json['statusChangedAt'] as String?,
      statusNote = json['statusNote'] as String?,
      fireEvent = json['fireEvent'] == null
          ? null
          : MapFireEvent.fromJson(json['fireEvent'] as Map<String, dynamic>);

  String get operatingStatus => switch (status) {
    'OPERATIONAL' => 'Hoạt động',
    'MAINTENANCE' => 'Bảo trì',
    'BROKEN' => 'Hỏng',
    'OUT_OF_SERVICE' => 'Ngừng hoạt động',
    _ => 'Chưa rõ trạng thái',
  };

  String get statusLabel => switch (fireEvent) {
    MapFireEvent(simulated: true) => 'Báo cháy mô phỏng',
    MapFireEvent() => 'Báo cháy',
    null => operatingStatus,
  };
}

class MapFloor {
  final Map<int, MapApartment> apartments;
  final Map<(MapDeviceType, int), MapDevice> devices;

  MapFloor.fromJson(Map<String, dynamic> json)
    : apartments = {
        for (final row
            in (json['apartments'] as List).cast<Map<String, dynamic>>())
          row['slot'] as int: MapApartment.fromJson(row),
      },
      devices = {
        for (final device
            in (json['devices'] as List).cast<Map<String, dynamic>>().map(
              MapDevice.fromJson,
            ))
          (device.type, device.slot): device,
      };
}

String mapNumber(int number) => number.toString().padLeft(2, '0');
