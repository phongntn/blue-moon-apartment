import '../../core/api_client.dart';
import 'parking_models.dart';

class ParkingService {
  final ApiClient apiClient;

  ParkingService(this.apiClient);

  Future<List<ParkingArea>> getParkingAreas() async {
    final res = await apiClient.get('/parking-areas');
    final raw = (res['data'] as List<dynamic>?) ?? const [];
    return raw
        .map((e) => ParkingArea.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<ParkingRegistration>> getRegistrations({String? status}) async {
    final query = (status != null && status.isNotEmpty)
        ? '?status=${Uri.encodeQueryComponent(status)}'
        : '';
    final res = await apiClient.get('/parking-registrations$query');
    final raw = (res['data'] as List<dynamic>?) ?? const [];
    return raw
        .map((e) => ParkingRegistration.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<ParkingRegistration> createRegistration({
    required String apartmentId,
    required String licensePlate,
    required String vehicleType,
    required String requestedStartDate,
    String? brand,
    String? color,
  }) async {
    final trimmedBrand = brand?.trim();
    final trimmedColor = color?.trim();

    final res = await apiClient.post(
      '/parking-registrations',
      body: {
        'apartmentId': apartmentId,
        'licensePlate': licensePlate.trim().toUpperCase(),
        'vehicleType': vehicleType,
        'requestedStartDate': requestedStartDate,
        'brand': (trimmedBrand == null || trimmedBrand.isEmpty)
            ? null
            : trimmedBrand,
        'color': (trimmedColor == null || trimmedColor.isEmpty)
            ? null
            : trimmedColor,
      },
    );

    final data = res['data'] as Map<String, dynamic>?;
    if (data == null) {
      throw ApiException(
        500,
        'INVALID_RESPONSE',
        'Phản hồi đăng ký gửi xe không hợp lệ.',
      );
    }
    return ParkingRegistration.fromJson(data);
  }
}
