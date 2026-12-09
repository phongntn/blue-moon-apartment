class RequestCategory {
  final String id;
  final String code;
  final String name;
  final String? description;

  const RequestCategory({
    required this.id,
    required this.code,
    required this.name,
    this.description,
  });

  factory RequestCategory.fromJson(Map<String, dynamic> json) {
    return RequestCategory(
      id: json['id'].toString(),
      code: (json['code'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      description: json['description'] as String?,
    );
  }
}

class RequestUserRef {
  final String id;
  final String displayName;
  final String? role;

  const RequestUserRef({
    required this.id,
    required this.displayName,
    this.role,
  });

  factory RequestUserRef.fromJson(Map<String, dynamic> json) {
    return RequestUserRef(
      id: json['id'].toString(),
      displayName: (json['displayName'] as String?) ?? 'Không rõ',
      role: json['role'] as String?,
    );
  }
}

class RequestHistoryItem {
  final String id;
  final String action; // SUBMITTED | STATUS_CHANGED | REPLIED
  final String? previousStatus;
  final String? newStatus;
  final String? content;
  final DateTime recordedAt;
  final RequestUserRef recordedBy;

  const RequestHistoryItem({
    required this.id,
    required this.action,
    this.previousStatus,
    this.newStatus,
    this.content,
    required this.recordedAt,
    required this.recordedBy,
  });

  factory RequestHistoryItem.fromJson(Map<String, dynamic> json) {
    final recordedByJson = json['recordedBy'] as Map<String, dynamic>?;
    return RequestHistoryItem(
      id: json['id'].toString(),
      action: (json['action'] as String?) ?? '',
      previousStatus: json['previousStatus'] as String?,
      newStatus: json['newStatus'] as String?,
      content: json['content'] as String?,
      recordedAt:
          DateTime.tryParse(json['recordedAt']?.toString() ?? '') ??
          DateTime.now(),
      recordedBy: recordedByJson != null
          ? RequestUserRef.fromJson(recordedByJson)
          : const RequestUserRef(id: '', displayName: 'Hệ thống'),
    );
  }
}

class ServiceRequest {
  final String id;
  final String requestNumber;
  final String title;
  final String status; // NEW | IN_PROGRESS | RESOLVED | REJECTED | CANCELLED
  final RequestCategory category;
  final String? apartmentId;
  final String? apartmentNumber;
  final RequestUserRef submittedBy;
  final DateTime submittedAt;
  final DateTime lastUpdatedAt;
  final DateTime? closedAt;
  final String? description;
  final List<RequestHistoryItem> history;

  const ServiceRequest({
    required this.id,
    required this.requestNumber,
    required this.title,
    required this.status,
    required this.category,
    this.apartmentId,
    this.apartmentNumber,
    required this.submittedBy,
    required this.submittedAt,
    required this.lastUpdatedAt,
    this.closedAt,
    this.description,
    this.history = const [],
  });

  bool get isCancellable => status == 'NEW';

  String get statusLabel {
    switch (status) {
      case 'NEW':
        return 'Mới gửi';
      case 'IN_PROGRESS':
        return 'Đang xử lý';
      case 'RESOLVED':
        return 'Đã giải quyết';
      case 'REJECTED':
        return 'Từ chối';
      case 'CANCELLED':
        return 'Đã hủy';
      default:
        return status;
    }
  }

  factory ServiceRequest.fromJson(Map<String, dynamic> json) {
    final categoryJson = json['category'] as Map<String, dynamic>?;
    final submittedByJson = json['submittedBy'] as Map<String, dynamic>?;
    final rawHistory = json['history'] as List<dynamic>?;

    return ServiceRequest(
      id: json['id'].toString(),
      requestNumber: (json['requestNumber'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      status: (json['status'] as String?) ?? 'NEW',
      category: categoryJson != null
          ? RequestCategory.fromJson(categoryJson)
          : const RequestCategory(id: '', code: '', name: 'Khác'),
      apartmentId: json['apartmentId']?.toString(),
      apartmentNumber: json['apartmentNumber'] as String?,
      submittedBy: submittedByJson != null
          ? RequestUserRef.fromJson(submittedByJson)
          : const RequestUserRef(id: '', displayName: 'Cư dân'),
      submittedAt:
          DateTime.tryParse(json['submittedAt']?.toString() ?? '') ??
          DateTime.now(),
      lastUpdatedAt:
          DateTime.tryParse(json['lastUpdatedAt']?.toString() ?? '') ??
          DateTime.now(),
      closedAt: json['closedAt'] != null
          ? DateTime.tryParse(json['closedAt'].toString())
          : null,
      description: json['description'] as String?,
      history: rawHistory == null
          ? const []
          : rawHistory
                .map(
                  (e) => RequestHistoryItem.fromJson(e as Map<String, dynamic>),
                )
                .toList(),
    );
  }
}
