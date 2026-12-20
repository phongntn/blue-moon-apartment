import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import 'operations_models.dart';

class ServiceRequestsView extends StatefulWidget {
  final ApiClient apiClient;
  const ServiceRequestsView({super.key, required this.apiClient});

  @override
  State<ServiceRequestsView> createState() => _ServiceRequestsViewState();
}

class _ServiceRequestsViewState extends State<ServiceRequestsView> {
  bool _loading = true;
  String? _error;

  String? _filterStatus;
  String? _filterCategoryId;
  List<RequestCategory> _categories = const [];
  List<ServiceRequestSummary> _requests = const [];

  @override
  void initState() {
    super.initState();
    _initLoad();
  }

  Future<void> _initLoad() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final catRes = await widget.apiClient.get('/request-categories');
      final rawCats = (catRes['data'] as List<dynamic>?) ?? const [];
      if (!mounted) return;
      setState(() {
        _categories = rawCats
            .map((e) => RequestCategory.fromJson(e as Map<String, dynamic>))
            .toList();
      });
      await _fetchRequests();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Không thể tải danh mục phản ánh.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _fetchRequests() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final params = <String, String>{};
    if (_filterStatus != null) params['status'] = _filterStatus!;
    if (_filterCategoryId != null) params['categoryId'] = _filterCategoryId!;
    final query =
        params.isEmpty ? '' : '?${Uri(queryParameters: params).query}';

    try {
      final res = await widget.apiClient.get('/service-requests$query');
      final raw = (res['data'] as List<dynamic>?) ?? const [];
      if (!mounted) return;
      setState(() {
        _requests = raw
            .map((e) =>
                ServiceRequestSummary.fromJson(e as Map<String, dynamic>))
            .toList();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể tải danh sách phản ánh.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openDetail(ServiceRequestSummary item) async {
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ServiceRequestDetailModal(
        apiClient: widget.apiClient,
        requestId: item.id,
      ),
    );
    if (changed == true && mounted) _fetchRequests();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Xử lý Phản ánh & Khiếu nại',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Tiếp nhận, chuyển trạng thái và phản hồi yêu cầu từ cư dân (REQ-03).',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                ],
              ),
              OutlinedButton.icon(
                onPressed: _loading ? null : _fetchRequests,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Làm mới'),
              ),
            ],
          ),
          const SizedBox(height: 18),

          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              children: [
                SizedBox(
                  width: 200,
                  child: DropdownButtonFormField<String?>(
                    initialValue: _filterStatus,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Trạng thái',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: null, child: Text('Tất cả')),
                      DropdownMenuItem(value: 'NEW', child: Text('NEW (Mới)')),
                      DropdownMenuItem(
                          value: 'IN_PROGRESS',
                          child: Text('IN_PROGRESS (Đang xử lý)')),
                      DropdownMenuItem(
                          value: 'RESOLVED',
                          child: Text('RESOLVED (Đã xong)')),
                      DropdownMenuItem(
                          value: 'REJECTED', child: Text('REJECTED (Từ chối)')),
                      DropdownMenuItem(
                          value: 'CANCELLED',
                          child: Text('CANCELLED (Đã hủy)')),
                    ],
                    onChanged: (v) {
                      setState(() => _filterStatus = v);
                      _fetchRequests();
                    },
                  ),
                ),
                SizedBox(
                  width: 220,
                  child: DropdownButtonFormField<String?>(
                    initialValue: _filterCategoryId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Danh mục',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('Tất cả')),
                      ..._categories.map(
                        (c) => DropdownMenuItem(
                          value: c.id,
                          child: Text(c.name),
                        ),
                      ),
                    ],
                    onChanged: (v) {
                      setState(() => _filterCategoryId = v);
                      _fetchRequests();
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!,
                                style:
                                    const TextStyle(color: Color(0xFFB91C1C))),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: _fetchRequests,
                              child: const Text('Thử lại'),
                            ),
                          ],
                        ),
                      )
                    : _buildTable(),
          ),
        ],
      ),
    );
  }

  Widget _buildTable() {
    if (_requests.isEmpty) {
      return const Center(
        child: Text(
          'Chưa có phản ánh nào phù hợp.',
          style: TextStyle(color: Color(0xFF64748B)),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: const BoxDecoration(
              color: Color(0xFFE2E8F0),
              borderRadius: BorderRadius.vertical(top: Radius.circular(9)),
            ),
            child: const Row(
              children: [
                Expanded(
                  flex: 2,
                  child:
                      Text('Mã đơn', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 3,
                  child: Text('Tiêu đề',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 1,
                  child:
                      Text('Căn', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('Danh mục',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('Trạng thái',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('Thao tác',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              itemCount: _requests.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, color: Color(0xFFE2E8F0)),
              itemBuilder: (context, idx) {
                final r = _requests[idx];
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: Text(
                          r.requestNumber,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Expanded(flex: 3, child: Text(r.title)),
                      Expanded(
                        flex: 1,
                        child: Text(r.apartmentNumber ?? '-'),
                      ),
                      Expanded(flex: 2, child: Text(r.categoryName)),
                      Expanded(
                        flex: 2,
                        child: Text(
                          r.status,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: r.status == 'RESOLVED'
                                ? const Color(0xFF15803D)
                                : r.status == 'REJECTED' ||
                                        r.status == 'CANCELLED'
                                    ? const Color(0xFFB91C1C)
                                    : const Color(0xFFD97706),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () => _openDetail(r),
                            child: const Text('Xem & Xử lý'),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ServiceRequestDetailModal extends StatefulWidget {
  final ApiClient apiClient;
  final String requestId;

  const _ServiceRequestDetailModal({
    required this.apiClient,
    required this.requestId,
  });

  @override
  State<_ServiceRequestDetailModal> createState() =>
      _ServiceRequestDetailModalState();
}

class _ServiceRequestDetailModalState
    extends State<_ServiceRequestDetailModal> {
  bool _loading = true;
  bool _submitting = false;
  bool _mutated = false;
  String? _error;
  ServiceRequestDetail? _detail;

  final _noteCtrl = TextEditingController();
  final _replyCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    _replyCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.apiClient
          .get('/service-requests/${widget.requestId}');
      if (!mounted) return;
      setState(() {
        _detail =
            ServiceRequestDetail.fromJson(res['data'] as Map<String, dynamic>);
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể tải chi tiết phản ánh.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _changeStatus(String nextStatus) async {
    final d = _detail;
    if (d == null) return;
    final note = _noteCtrl.text.trim();
    if ((nextStatus == 'RESOLVED' || nextStatus == 'REJECTED') &&
        note.isEmpty) {
      setState(() {
        _error = 'Vui lòng nhập ghi chú kết quả trước khi hoàn thành/từ chối.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final res = await widget.apiClient.post(
        '/service-requests/${d.id}/status',
        body: {
          'status': nextStatus,
          'expectedStatus': d.status,
          if (note.isNotEmpty) 'note': note,
        },
      );
      if (!mounted) return;
      setState(() {
        _detail =
            ServiceRequestDetail.fromJson(res['data'] as Map<String, dynamic>);
        _mutated = true;
        _noteCtrl.clear();
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.code == 'STATUS_CHANGED'
              ? 'Trạng thái phản ánh đã bị thay đổi bởi người khác. Vui lòng bấm Tải lại.'
              : e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Không thể đổi trạng thái phản ánh. Vui lòng thử lại.';
        });
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _sendReply() async {
    final d = _detail;
    if (d == null) return;
    final content = _replyCtrl.text.trim();
    if (content.isEmpty) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final res = await widget.apiClient.post(
        '/service-requests/${d.id}/replies',
        body: {'content': content},
      );
      if (!mounted) return;
      setState(() {
        _detail =
            ServiceRequestDetail.fromJson(res['data'] as Map<String, dynamic>);
        _mutated = true;
        _replyCtrl.clear();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Không thể gửi trả lời. Tải lại để kiểm tra trước khi thử lại.';
        });
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    final isClosed = d != null &&
        (d.status == 'RESOLVED' ||
            d.status == 'REJECTED' ||
            d.status == 'CANCELLED');

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF94A3B8)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(26),
          child: _loading
              ? const SizedBox(
                  height: 180,
                  child: Center(child: CircularProgressIndicator()),
                )
              : d == null
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error ?? 'Lỗi tải dữ liệu',
                            style: const TextStyle(color: Color(0xFFB91C1C))),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(_mutated),
                          child: const Text('Đóng'),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 10,
                          children: [
                            Text(
                              '${d.requestNumber} — ${d.title}',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              d.status,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF263852),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Căn ${d.apartmentNumber ?? '-'} · ${d.categoryName} · Người gửi: ${d.submittedByName}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Text(d.description),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Text(_error!,
                              style: const TextStyle(
                                  color: Color(0xFFB91C1C), fontSize: 12)),
                        ],
                        if (!isClosed) ...[
                          const SizedBox(height: 16),
                          TextField(
                            controller: _noteCtrl,
                            decoration: const InputDecoration(
                              isDense: true,
                              labelText:
                                  'Ghi chú xử lý (bắt buộc khi Hoàn thành / Từ chối)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              if (d.status == 'NEW')
                                FilledButton(
                                  onPressed: _submitting
                                      ? null
                                      : () => _changeStatus('IN_PROGRESS'),
                                  child: const Text('Tiếp nhận (IN_PROGRESS)'),
                                ),
                              if (d.status == 'IN_PROGRESS')
                                FilledButton(
                                  onPressed: _submitting
                                      ? null
                                      : () => _changeStatus('RESOLVED'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFF15803D),
                                  ),
                                  child: const Text('Hoàn thành (RESOLVED)'),
                                ),
                              OutlinedButton(
                                onPressed: _submitting
                                    ? null
                                    : () => _changeStatus('REJECTED'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFFDC2626),
                                ),
                                child: const Text('Từ chối (REJECTED)'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _replyCtrl,
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    labelText: 'Gửi câu trả lời (giữ trạng thái)',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              OutlinedButton(
                                onPressed: _submitting ? null : _sendReply,
                                child: const Text('Gửi trả lời'),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 16),
                        const Text(
                          'Lịch sử xử lý:',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 6),
                        ...d.history.map(
                          (h) => Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(
                              '• [${h.action}] ${h.recordedByName}: '
                              '${h.newStatus != null ? '${h.previousStatus ?? '-'} → ${h.newStatus}. ' : ''}'
                              '${h.content ?? ''}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: _load,
                              child: const Text('Tải lại'),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              onPressed: () =>
                                  Navigator.of(context).pop(_mutated),
                              child: const Text('Đóng'),
                            ),
                          ],
                        ),
                      ],
                    ),
        ),
      ),
    );
  }
}
