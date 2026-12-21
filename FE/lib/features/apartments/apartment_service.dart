import '../../core/api_client.dart';
import 'apartment_models.dart';

class ApartmentService {
  final ApiClient apiClient;

  ApartmentService(this.apiClient);

  Future<ApartmentDetail> getApartmentDetail(String apartmentId) async {
    final res = await apiClient.get('/apartments/$apartmentId');
    return ApartmentDetail.fromJson(res['data'] as Map<String, dynamic>);
  }

  Future<List<ResidencyItem>> getResidencies(
    String apartmentId, {
    String scope = 'current',
  }) async {
    final res = await apiClient.get(
      '/apartments/$apartmentId/residencies?scope=$scope',
    );
    final raw = (res['data'] as List<dynamic>?) ?? const [];
    return raw
        .map((e) => ResidencyItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<ApartmentStatusHistoryItem>> getStatusHistory(
    String apartmentId,
  ) async {
    final res = await apiClient.get('/apartments/$apartmentId/status-history');
    final raw = (res['data'] as List<dynamic>?) ?? const [];
    return raw
        .map(
          (e) => ApartmentStatusHistoryItem.fromJson(e as Map<String, dynamic>),
        )
        .toList();
  }

  Future<void> updateResident({
    required String apartmentId,
    required String residentId,
    required String fullName,
    String? phoneNumber,
    String? residencyType,
  }) async {
    final trimmedPhone = phoneNumber?.trim();
    await apiClient.patch(
      '/apartments/$apartmentId/residents/$residentId',
      body: {
        'fullName': fullName.trim(),
        'phoneNumber': (trimmedPhone == null || trimmedPhone.isEmpty)
            ? null
            : trimmedPhone,
        if (residencyType != null) 'residencyType': residencyType,
      },
    );
  }
}
