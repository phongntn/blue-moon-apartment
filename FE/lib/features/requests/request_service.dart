import '../../core/api_client.dart';
import 'request_models.dart';

class RequestService {
  final ApiClient apiClient;

  RequestService(this.apiClient);

  Future<List<RequestCategory>> getCategories() async {
    final res = await apiClient.get('/request-categories');
    final raw = (res['data'] as List<dynamic>?) ?? const [];
    return raw
        .map((e) => RequestCategory.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<ServiceRequest>> getServiceRequests({
    String? status,
    String? apartmentId,
  }) async {
    final params = <String>[];
    if (status != null && status.isNotEmpty) {
      params.add('status=${Uri.encodeQueryComponent(status)}');
    }
    if (apartmentId != null && apartmentId.isNotEmpty) {
      params.add('apartmentId=${Uri.encodeQueryComponent(apartmentId)}');
    }
    final query = params.isEmpty ? '' : '?${params.join('&')}';

    final res = await apiClient.get('/service-requests$query');
    final raw = (res['data'] as List<dynamic>?) ?? const [];
    return raw
        .map((e) => ServiceRequest.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<ServiceRequest> getServiceRequestDetail(String requestId) async {
    final res = await apiClient.get('/service-requests/$requestId');
    final data = res['data'] as Map<String, dynamic>?;
    if (data == null) {
      throw ApiException(
        500,
        'INVALID_RESPONSE',
        'Dữ liệu phản ánh không hợp lệ.',
      );
    }
    return ServiceRequest.fromJson(data);
  }

  Future<ServiceRequest> createServiceRequest({
    required String apartmentId,
    required String categoryId,
    required String title,
    required String description,
  }) async {
    final res = await apiClient.post(
      '/service-requests',
      body: {
        'apartmentId': apartmentId,
        'categoryId': categoryId,
        'title': title.trim(),
        'description': description.trim(),
      },
    );
    final data = res['data'] as Map<String, dynamic>?;
    if (data == null) {
      throw ApiException(
        500,
        'INVALID_RESPONSE',
        'Phản hồi tạo phản ánh không hợp lệ.',
      );
    }
    return ServiceRequest.fromJson(data);
  }

  Future<ServiceRequest> cancelServiceRequest({
    required String requestId,
    required String expectedStatus,
  }) async {
    final res = await apiClient.post(
      '/service-requests/$requestId/status',
      body: {'status': 'CANCELLED', 'expectedStatus': expectedStatus},
    );
    final data = res['data'] as Map<String, dynamic>?;
    if (data == null) {
      throw ApiException(
        500,
        'INVALID_RESPONSE',
        'Phản hồi cập nhật trạng thái không hợp lệ.',
      );
    }
    return ServiceRequest.fromJson(data);
  }
}
