import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import '../../core/date_formatters.dart';

class FacilityItem {
  final String id;
  final String code;
  final String name;
  final String
  type; // ELEVATOR | WATER_PUMP | GENERATOR | FIRE_SAFETY | CAMERA | LIGHTING | OTHER
  final String? location;
  final String status; // OPERATIONAL | MAINTENANCE | BROKEN | OUT_OF_SERVICE
  final String? installedOn;
  final String? statusChangedAt;

  const FacilityItem({
    required this.id,
    required this.code,
    required this.name,
    required this.type,
    required this.location,
    required this.status,
    required this.installedOn,
    required this.statusChangedAt,
  });

  String get typeLabel {
    switch (type) {
      case 'ELEVATOR':
        return 'Thang máy';
      case 'WATER_PUMP':
        return 'Máy bơm nước';
      case 'GENERATOR':
        return 'Máy phát điện';
      case 'FIRE_SAFETY':
        return 'Hệ thống PCCC';
      case 'CAMERA':
        return 'Camera an ninh';
      case 'LIGHTING':
        return 'Hệ thống chiếu sáng';
      case 'OTHER':
        return 'Thiết bị khác';
      default:
        return type;
    }
  }

  String get statusLabel {
    switch (status) {
      case 'OPERATIONAL':
        return 'Hoạt động bình thường';
      case 'MAINTENANCE':
        return 'Đang bảo trì';
      case 'BROKEN':
        return 'Đang gặp sự cố';
      case 'OUT_OF_SERVICE':
        return 'Ngừng hoạt động';
      default:
        return status;
    }
  }

  factory FacilityItem.fromJson(Map<String, dynamic> json) {
    return FacilityItem(
      id: json['id'].toString(),
      code: (json['code'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      type: (json['type'] ?? 'OTHER').toString(),
      location: json['location'] as String?,
      status: (json['status'] ?? 'OPERATIONAL').toString(),
      installedOn: json['installedOn'] as String?,
      statusChangedAt: json['statusChangedAt'] as String?,
    );
  }
}

class FacilitiesScreen extends StatefulWidget {
  final ApiClient apiClient;
  const FacilitiesScreen({super.key, required this.apiClient});

  @override
  State<FacilitiesScreen> createState() => _FacilitiesScreenState();
}

class _FacilitiesScreenState extends State<FacilitiesScreen> {
  bool _loading = true;
  String? _error;
  String _statusFilter = 'ALL';
  List<FacilityItem> _items = const [];

  @override
  void initState() {
    super.initState();
    _fetchFacilities();
  }

  Future<void> _fetchFacilities() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final res = await widget.apiClient.get('/facilities');
      final raw = (res['data'] as List<dynamic>?) ?? const [];
      if (!mounted) return;
      setState(() {
        _items = raw
            .map((e) => FacilityItem.fromJson(e as Map<String, dynamic>))
            .toList();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không thể tải trạng thái thiết bị tòa nhà.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openFacilityDetail(FacilityItem item) async {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) =>
          _FacilityDetailSheet(apiClient: widget.apiClient, initialItem: item),
    );
  }

  (Color, Color) _statusColors(String status) {
    switch (status) {
      case 'OPERATIONAL':
        return (const Color(0xFF15803D), const Color(0xFFDCFCE7));
      case 'MAINTENANCE':
        return (const Color(0xFFB45309), const Color(0xFFFEF3C7));
      case 'BROKEN':
      case 'OUT_OF_SERVICE':
        return (const Color(0xFFB91C1C), const Color(0xFFFEE2E2));
      default:
        return (const Color(0xFF475569), const Color(0xFFF1F5F9));
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _items.where((f) {
      if (_statusFilter == 'ALL') return true;
      if (_statusFilter == 'ISSUE') {
        return f.status == 'MAINTENANCE' ||
            f.status == 'BROKEN' ||
            f.status == 'OUT_OF_SERVICE';
      }
      return f.status == 'OPERATIONAL';
    }).toList();

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Thiết bị & Tiện ích tòa nhà'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1E293B),
        elevation: 0,
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Row(
              children: [
                ChoiceChip(
                  label: Text('Tất cả (${_items.length})'),
                  selected: _statusFilter == 'ALL',
                  onSelected: (_) => setState(() => _statusFilter = 'ALL'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Đang hoạt động'),
                  selected: _statusFilter == 'OK',
                  onSelected: (_) => setState(() => _statusFilter = 'OK'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Bảo trì / Sự cố'),
                  selected: _statusFilter == 'ISSUE',
                  onSelected: (_) => setState(() => _statusFilter = 'ISSUE'),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFCBD5E1)),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Color(0xFFB91C1C)),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: _fetchFacilities,
                            child: const Text('Thử lại'),
                          ),
                        ],
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _fetchFacilities,
                    child: filtered.isEmpty
                        ? ListView(
                            padding: const EdgeInsets.all(32),
                            children: const [
                              SizedBox(height: 48),
                              Text(
                                'Không có thiết bị nào trong mục này.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Color(0xFF64748B)),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, idx) {
                              final item = filtered[idx];
                              final colors = _statusColors(item.status);
                              return Card(
                                margin: EdgeInsets.zero,
                                elevation: 0,
                                color: const Color(0xFFF8FAFC),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: const BorderSide(
                                    color: Color(0xFFCBD5E1),
                                  ),
                                ),
                                child: ListTile(
                                  onTap: () => _openFacilityDetail(item),
                                  title: Text(
                                    item.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      '${item.code} · ${item.typeLabel}'
                                      '${item.location != null && item.location!.isNotEmpty ? ' · ${item.location}' : ''}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF64748B),
                                      ),
                                    ),
                                  ),
                                  trailing: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.$2,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      item.statusLabel,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: colors.$1,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _FacilityDetailSheet extends StatefulWidget {
  final ApiClient apiClient;
  final FacilityItem initialItem;

  const _FacilityDetailSheet({
    required this.apiClient,
    required this.initialItem,
  });

  @override
  State<_FacilityDetailSheet> createState() => _FacilityDetailSheetState();
}

class _FacilityDetailSheetState extends State<_FacilityDetailSheet> {
  late FacilityItem _item;
  bool _refreshing = true;

  @override
  void initState() {
    super.initState();
    _item = widget.initialItem;
    _loadLatest();
  }

  Future<void> _loadLatest() async {
    try {
      final res = await widget.apiClient.get('/facilities/${_item.id}');
      final data = res['data'] as Map<String, dynamic>?;
      if (data != null && mounted) {
        setState(() => _item = FacilityItem.fromJson(data));
      }
    } catch (_) {
      // Giữ nguyên dữ liệu từ danh sách nếu gọi chi tiết lỗi.
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  String _formatStatusChangedAt(String raw) {
    final parsed = DateTime.tryParse(raw);
    if (parsed != null) {
      return formatDateTime(parsed);
    }
    return formatDateString(raw);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFF94A3B8),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _item.name,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                ),
                if (_refreshing)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text('Mã thiết bị: ${_item.code}'),
            const SizedBox(height: 4),
            Text('Loại thiết bị: ${_item.typeLabel}'),
            if (_item.location != null && _item.location!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('Vị trí: ${_item.location}'),
            ],
            const SizedBox(height: 4),
            Text('Trạng thái: ${_item.statusLabel}'),
            if (_item.installedOn != null && _item.installedOn!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('Ngày lắp đặt: ${formatDateString(_item.installedOn!)}'),
            ],
            if (_item.statusChangedAt != null &&
                _item.statusChangedAt!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Cập nhật trạng thái: ${_formatStatusChangedAt(_item.statusChangedAt!)}',
              ),
            ],
          ],
        ),
      ),
    );
  }
}
