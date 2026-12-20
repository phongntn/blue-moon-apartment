import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import '../../core/date_formatters.dart';
import '../apartments/apartment_models.dart';
import 'create_request_screen.dart';
import 'request_badges.dart';
import 'request_detail_screen.dart';
import 'request_models.dart';
import 'request_service.dart';

class RequestListScreen extends StatefulWidget {
  final ApiClient apiClient;
  final List<ApartmentSummary> apartments;

  const RequestListScreen({
    super.key,
    required this.apiClient,
    required this.apartments,
  });

  @override
  State<RequestListScreen> createState() => _RequestListScreenState();
}

class _RequestListScreenState extends State<RequestListScreen> {
  late final RequestService _requestService;

  List<ServiceRequest> _requests = const [];
  String? _selectedStatus;
  bool _isLoading = true;
  String? _errorMessage;

  static const _statusFilters = <(String?, String)>[
    (null, 'Tất cả'),
    ('NEW', 'Mới gửi'),
    ('IN_PROGRESS', 'Đang xử lý'),
    ('RESOLVED', 'Đã giải quyết'),
    ('REJECTED', 'Từ chối'),
    ('CANCELLED', 'Đã hủy'),
  ];

  @override
  void initState() {
    super.initState();
    _requestService = RequestService(widget.apiClient);
    _loadRequests();
  }

  Future<void> _loadRequests() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final list = await _requestService.getServiceRequests(
        status: _selectedStatus,
      );
      if (!mounted) return;
      setState(() {
        _requests = list;
        _isLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Không thể tải danh sách phản ánh.';
        _isLoading = false;
      });
    }
  }

  Future<void> _openCreateScreen() async {
    final created = await Navigator.of(context).push<ServiceRequest>(
      MaterialPageRoute(
        builder: (_) => CreateRequestScreen(
          apiClient: widget.apiClient,
          apartments: widget.apartments,
        ),
      ),
    );
    if (created != null) {
      _loadRequests();
    }
  }

  Future<void> _openDetailScreen(ServiceRequest item) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => RequestDetailScreen(
          apiClient: widget.apiClient,
          requestId: item.id,
          initialSummary: item,
        ),
      ),
    );
    if (changed == true) {
      _loadRequests();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Phản ánh & Kiến nghị'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1E293B),
        elevation: 0,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreateScreen,
        backgroundColor: const Color(0xFF263852),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Gửi phản ánh'),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: _statusFilters.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final filter = _statusFilters[index];
                final isSelected = _selectedStatus == filter.$1;
                return ChoiceChip(
                  label: Text(filter.$2),
                  selected: isSelected,
                  onSelected: (_) {
                    if (_selectedStatus != filter.$1) {
                      setState(() => _selectedStatus = filter.$1);
                      _loadRequests();
                    }
                  },
                );
              },
            ),
          ),
          const Divider(height: 1, color: Color(0xFFCBD5E1)),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Color(0xFF64748B)),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: _loadRequests,
                            child: const Text('Thử lại'),
                          ),
                        ],
                      ),
                    ),
                  )
                : _requests.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(
                            Icons.feedback_outlined,
                            size: 48,
                            color: Color(0xFF64748B),
                          ),
                          SizedBox(height: 12),
                          Text(
                            'Chưa có phản ánh nào.',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Nhấn "Gửi phản ánh" bên dưới để báo sự cố hoặc góp ý với Ban quản lý.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _loadRequests,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                      itemCount: _requests.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final item = _requests[index];
                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _openDetailScreen(item),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(0xFFCBD5E1),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        '${item.requestNumber}'
                                        '${item.apartmentNumber != null ? ' · Căn ${item.apartmentNumber}' : ''}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF263852),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    RequestStatusBadge(
                                      status: item.status,
                                      label: item.statusLabel,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  item.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF1E293B),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.label_outline_rounded,
                                      size: 14,
                                      color: Color(0xFF64748B),
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        item.category.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFF64748B),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      formatDate(item.submittedAt),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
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
