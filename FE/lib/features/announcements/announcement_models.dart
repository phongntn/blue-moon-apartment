class AnnouncementPublisher {
  final String id;
  final String displayName;

  const AnnouncementPublisher({
    required this.id,
    required this.displayName,
  });

  factory AnnouncementPublisher.fromJson(Map<String, dynamic> json) {
    return AnnouncementPublisher(
      id: json['id'].toString(),
      displayName: (json['displayName'] as String?) ?? 'Ban quản lý',
    );
  }
}

class AnnouncementItem {
  final String id;
  final String title;
  final String content;
  final String status;
  final String audience;
  final DateTime createdAt;
  final DateTime? publishedAt;
  final AnnouncementPublisher? publishedBy;
  final DateTime? expiresAt;
  final DateTime? readAt;

  const AnnouncementItem({
    required this.id,
    required this.title,
    required this.content,
    required this.status,
    required this.audience,
    required this.createdAt,
    required this.publishedAt,
    required this.publishedBy,
    required this.expiresAt,
    required this.readAt,
  });

  bool get isRead => readAt != null;
  bool get isBuildingWide => audience == 'ALL';
  DateTime get displayTime => publishedAt ?? createdAt;

  factory AnnouncementItem.fromJson(Map<String, dynamic> json) {
    final pubJson = json['publishedBy'] as Map<String, dynamic>?;
    return AnnouncementItem(
      id: json['id'].toString(),
      title: (json['title'] as String?) ?? '',
      content: (json['content'] as String?) ?? '',
      status: (json['status'] as String?) ?? 'PUBLISHED',
      audience: (json['audience'] as String?) ?? 'ALL',
      createdAt: DateTime.parse(json['createdAt'] as String),
      publishedAt: _parseOptionalDate(json['publishedAt']),
      publishedBy:
          pubJson == null ? null : AnnouncementPublisher.fromJson(pubJson),
      expiresAt: _parseOptionalDate(json['expiresAt']),
      readAt: _parseOptionalDate(json['readAt']),
    );
  }

  static DateTime? _parseOptionalDate(Object? value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.tryParse(value);
  }
}

String formatAnnouncementDateTime(DateTime dt) {
  final local = dt.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year} '
      '${two(local.hour)}:${two(local.minute)}';
}
