import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import 'request_models.dart';
import 'request_service.dart';

class RequestDetailScreen extends StatefulWidget {
  final ApiClient apiClient;
  final String requestId;
  final ServiceRequest? initialSummary;

  const RequestDetailScreen({
    super.key,
    required this.apiClient,
    required this.requestId,
    this.initialSummary,
  });

  @override
  State<RequestDetailScreen> createState() => _RequestDetailScreenState();
}

class _RequestDetailScreenState extends State<RequestDetailScreen> {
  late final RequestService _requestService;

  ServiceRequest? _detail;
  bool _isLoading = true;
  bool _isCancelling = false;
  bool _hasChanged = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _requestService = RequestService(widget.apiClient);
    _detail = widget.initialSummary;
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final data = await _requestService.getServiceRequestDetail(
        widget.requestId,
      );
      if (!mounted) return;
      setState(() {
        _detail = data;
        _isLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.code == 'REQUEST_NOT_FOUND'
            ? 'Không tìm thấy phản ánh hoặc bạn không có quyền xem.'
            : e.message;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Lỗi kết nối tới máy chủ.';
        _isLoading = false;
      });
    }
  }

  Future<void> _confirmAndCancel() async {
    final current = _detail;
    if (current == null || !current.isCancellable) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hủy phản ánh?'),
        content: Text(
          'Bạn có chắc chắn muốn hủy phản ánh ${current.requestNumber} không? '
          'Thao tác này không thể hoàn tác.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Đóng'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xác nhận hủy'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isCancelling = true);
    try {
      final updated = await _requestService.cancelServiceRequest(
        requestId: current.id,
        expectedStatus: current.status,
      );
      if (!mounted) return;
      setState(() {
        _detail = updated;
        _isCancelling = false;
        _hasChanged = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã hủy phản ánh thành công.'),
          backgroundColor: Color(0xFF15803D),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isCancelling = false);
      final msg = e.code == 'STATUS_CHANGED'
          ? 'Trạng thái phản ánh vừa được Ban quản lý cập nhật. Đang tải lại...'
          : e.message;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: const Color(0xFFDC2626)),
      );
      if (e.code == 'STATUS_CHANGED') {
        _loadDetail();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isCancelling = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Lỗi kết nối tới máy chủ.'),
          backgroundColor: Color(0xFFDC2626),
        ),
      );
    }
  }

  String _formatDateTime(DateTime dt) {
    final local = dt.toLocal();
    final d = local.day.toString().padLeft(2, '0');
    final m = local.month.toString().padLeft(2, '0');
    final y = local.year;
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$d/$m/$y $hh:$mm';
  }

  String _statusText(String? status) {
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
        return status ?? '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final req = _detail;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.of(context).pop(_hasChanged);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          title: Text(req?.requestNumber ?? 'Chi tiết phản ánh'),
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF1E293B),
          elevation: 0,
        ),
        body: _isLoading && req == null
            ? const Center(child: CircularProgressIndicator())
            : _errorMessage != null && req == null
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
                        onPressed: _loadDetail,
                        child: const Text('Thử lại'),
                      ),
                    ],
                  ),
                ),
              )
            : RefreshIndicator(
                onRefresh: _loadDetail,
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    _buildHeaderCard(req!),
                    const SizedBox(height: 16),
                    _buildDescriptionCard(req),
                    const SizedBox(height: 16),
                    _buildHistorySection(req),
                    if (req.isCancellable) ...[
                      const SizedBox(height: 24),
                      SizedBox(
                        height: 46,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFDC2626),
                            side: const BorderSide(color: Color(0xFFDC2626)),
                          ),
                          onPressed: _isCancelling ? null : _confirmAndCancel,
                          icon: _isCancelling
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Color(0xFFDC2626),
                                  ),
                                )
                              : const Icon(Icons.cancel_outlined, size: 18),
                          label: Text(
                            _isCancelling
                                ? 'Đang hủy phản ánh...'
                                : 'Hủy phản ánh này',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildHeaderCard(ServiceRequest req) {
    final badge = _statusBadgeStyle(req.status);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: badge.$2,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  req.statusLabel,
                  style: TextStyle(
                    color: badge.$1,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                req.requestNumber,
                style: const TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            req.title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFCBD5E1)),
          const SizedBox(height: 12),
          _infoRow('Căn hộ', req.apartmentNumber ?? 'Không xác định'),
          const SizedBox(height: 6),
          _infoRow('Danh mục', req.category.name),
          const SizedBox(height: 6),
          _infoRow('Người gửi', req.submittedBy.displayName),
          const SizedBox(height: 6),
          _infoRow('Thời gian gửi', _formatDateTime(req.submittedAt)),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Row(
      children: [
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              color: Color(0xFF1E293B),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDescriptionCard(ServiceRequest req) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Nội dung phản ánh',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            (req.description != null && req.description!.isNotEmpty)
                ? req.description!
                : (_isLoading ? 'Đang tải nội dung...' : 'Không có mô tả.'),
            style: const TextStyle(
              fontSize: 14,
              height: 1.5,
              color: Color(0xFF1E293B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistorySection(ServiceRequest req) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Tiến độ & Phản hồi từ Ban quản lý',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 12),
          if (req.history.isEmpty)
            Text(
              _isLoading
                  ? 'Đang tải lịch sử xử lý...'
                  : 'Chưa có cập nhật nào.',
              style: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
            )
          else
            ...req.history.map(_buildHistoryTile),
        ],
      ),
    );
  }

  Widget _buildHistoryTile(RequestHistoryItem item) {
    String actionTitle;
    IconData icon;
    Color iconColor;

    if (item.action == 'SUBMITTED') {
      actionTitle = 'Gửi phản ánh mới';
      icon = Icons.outbox_rounded;
      iconColor = const Color(0xFF263852);
    } else if (item.action == 'REPLIED') {
      actionTitle = 'Ban quản lý đã phản hồi';
      icon = Icons.chat_bubble_outline_rounded;
      iconColor = const Color(0xFF1D4ED8);
    } else {
      actionTitle = 'Cập nhật trạng thái: ${_statusText(item.newStatus)}';
      icon = Icons.sync_alt_rounded;
      iconColor = const Color(0xFFB45309);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 16, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  actionTitle,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${item.recordedBy.displayName} · ${_formatDateTime(item.recordedAt)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
                if (item.content != null &&
                    item.content!.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      item.content!,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  (Color, Color) _statusBadgeStyle(String status) {
    switch (status) {
      case 'NEW':
        return (const Color(0xFF1D4ED8), const Color(0xFFDBEAFE));
      case 'IN_PROGRESS':
        return (const Color(0xFFB45309), const Color(0xFFFEF3C7));
      case 'RESOLVED':
        return (const Color(0xFF15803D), const Color(0xFFDCFCE7));
      case 'REJECTED':
        return (const Color(0xFFB91C1C), const Color(0xFFFEE2E2));
      case 'CANCELLED':
      default:
        return (const Color(0xFF475569), const Color(0xFFF1F5F9));
    }
  }
}
