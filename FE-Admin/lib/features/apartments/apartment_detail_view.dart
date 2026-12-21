import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import 'apartment_models.dart';
import 'ownership_modal.dart';
import 'residency_modals.dart';

class ApartmentDetailView extends StatefulWidget {
  final ApiClient apiClient;
  final String apartmentId;
  final String apartmentTitle;
  final VoidCallback onBack;

  const ApartmentDetailView({
    super.key,
    required this.apiClient,
    required this.apartmentId,
    required this.apartmentTitle,
    required this.onBack,
  });

  @override
  State<ApartmentDetailView> createState() => _ApartmentDetailViewState();
}

class _ApartmentDetailViewState extends State<ApartmentDetailView> {
  bool _loading = true;
  bool _showHistory = false;
  String? _error;

  ApartmentDetail? _detail;
  List<ResidencyItem> _residencies = const [];
  List<ApartmentStatusHistoryEntry> _statusHistory = const [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final scope = _showHistory ? 'all' : 'current';
      final results = await Future.wait([
        widget.apiClient.get('/apartments/${widget.apartmentId}'),
        widget.apiClient.get(
          '/apartments/${widget.apartmentId}/residencies?scope=$scope',
        ),
      ]);

      final detailJson = results[0]['data'] as Map<String, dynamic>;
      final residencyRaw = (results[1]['data'] as List<dynamic>?) ?? const [];

      List<ApartmentStatusHistoryEntry> historyList = const [];
      try {
        final histRes = await widget.apiClient.get(
          '/apartments/${widget.apartmentId}/status-history',
        );
        final histRaw = (histRes['data'] as List<dynamic>?) ?? const [];
        historyList = histRaw
            .map(
              (e) => ApartmentStatusHistoryEntry.fromJson(
                e as Map<String, dynamic>,
              ),
            )
            .toList();
      } catch (_) {
        historyList = const [];
      }

      if (!mounted) return;
      setState(() {
        _detail = ApartmentDetail.fromJson(detailJson);
        _residencies = residencyRaw
            .map((e) => ResidencyItem.fromJson(e as Map<String, dynamic>))
            .toList();
        _statusHistory = historyList;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(
          () => _error = e.statusCode == 404
              ? 'Không tìm thấy căn hộ.'
              : 'Không thể tải chi tiết căn hộ. Vui lòng thử lại.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không thể tải chi tiết căn hộ.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openOwnershipModal() async {
    final detail = _detail;
    if (detail == null) return;

    final result = await showDialog<OwnershipModalResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          OwnershipModal(apiClient: widget.apiClient, apartment: detail),
    );

    if (!mounted) return;
    if (result == OwnershipModalResult.updated) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            detail.currentOwnership != null
                ? 'Đã chuyển chủ căn hộ ${detail.apartmentNumber} thành công.'
                : 'Đã gán chủ lần đầu cho căn hộ ${detail.apartmentNumber} thành công.',
          ),
        ),
      );
      _loadData();
    } else if (result == OwnershipModalResult.reloadRequired) {
      _loadData();
    }
  }

  Future<void> _openStatusModal() async {
    final detail = _detail;
    if (detail == null) return;

    final updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _ApartmentStatusModal(apiClient: widget.apiClient, apartment: detail),
    );
    if (updated == true && mounted) {
      _loadData();
    }
  }

  Future<void> _openCreateResidencyModal() async {
    final detail = _detail;
    if (detail == null) return;
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CreateResidencyModal(
        apiClient: widget.apiClient,
        apartmentId: widget.apartmentId,
        apartmentNumber: detail.apartmentNumber,
      ),
    );
    if (created == true && mounted) _loadData();
  }

  Future<void> _openEditResidentModal(ResidencyItem residency) async {
    final updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => EditResidentModal(
        apiClient: widget.apiClient,
        apartmentId: widget.apartmentId,
        residency: residency,
      ),
    );
    if (updated == true && mounted) _loadData();
  }

  Future<void> _openMoveOutModal(ResidencyItem residency) async {
    final ended = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => MoveOutModal(
        apiClient: widget.apiClient,
        apartmentId: widget.apartmentId,
        residency: residency,
      ),
    );
    if (ended == true && mounted) _loadData();
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    final hasOwner = detail?.currentOwnership != null;

    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back),
                tooltip: 'Quay lại danh sách căn hộ',
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Danh sách Căn hộ / Căn hộ ${detail?.apartmentNumber ?? widget.apartmentTitle}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: _loading ? null : _loadData,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Làm mới'),
              ),
              const SizedBox(width: 12),
              if (detail != null)
                FilledButton.icon(
                  onPressed: _openOwnershipModal,
                  icon: Icon(
                    hasOwner ? Icons.swap_horiz : Icons.person_add_alt_1,
                    size: 18,
                  ),
                  label: Text(
                    hasOwner ? 'Chuyển chủ căn hộ' : 'Gán chủ lần đầu',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF263852),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),

          if (_loading)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
            Expanded(child: _buildErrorView())
          else if (detail != null)
            Expanded(
              child: ListView(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _buildApartmentInfoCard(detail)),
                      const SizedBox(width: 16),
                      Expanded(child: _buildOwnershipCard(detail)),
                    ],
                  ),
                  const SizedBox(height: 24),
                  _buildResidencySection(),
                  const SizedBox(height: 24),
                  _buildStatusHistorySection(),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildApartmentInfoCard(ApartmentDetail d) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Thông tin căn hộ',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '• Số căn: ${d.apartmentNumber} · Tầng: ${d.floorNumber} · Diện tích: ${d.area} m²\n'
            '• Số phòng ngủ: ${d.bedroomCount ?? '-'} · Trạng thái bán: ${formatSaleStatus(d.saleStatus)}\n'
            '• Trạng thái bàn giao: ${formatHandoverStatus(d.handoverStatus)}',
            style: const TextStyle(
              fontSize: 13,
              height: 1.6,
              color: Color(0xFF475569),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _openStatusModal,
            icon: const Icon(Icons.edit_note, size: 16),
            label: const Text('Cập nhật trạng thái bán / bàn giao'),
          ),
        ],
      ),
    );
  }

  Widget _buildOwnershipCard(ApartmentDetail d) {
    final owner = d.currentOwnership;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Chủ sở hữu hiện tại',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 10),
          if (owner != null)
            Text(
              '• Họ và tên: ${owner.displayName ?? 'Chưa có thông tin'}\n'
              '• Tên đăng nhập: ${owner.username ?? 'Chưa có thông tin'}\n'
              '• Email: ${owner.email ?? 'Chưa có thông tin'}\n'
              '• Số điện thoại: ${owner.phoneNumber ?? 'Chưa cập nhật'}\n'
              '• Tình trạng tài khoản: ${formatAccountStatus(owner.status)}',
              style: const TextStyle(
                fontSize: 13,
                height: 1.6,
                color: Color(0xFF475569),
              ),
            )
          else
            const Text(
              'Căn hộ chưa có chủ sở hữu. Bấm “Gán chủ lần đầu” để chọn chủ nhà.',
              style: TextStyle(
                fontSize: 13,
                height: 1.6,
                color: Color(0xFF64748B),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildResidencySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            const Text(
              'Hồ sơ cư trú tại căn',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1E293B),
              ),
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Đang ở')),
                    ButtonSegment(value: true, label: Text('Tất cả lịch sử')),
                  ],
                  selected: {_showHistory},
                  onSelectionChanged: (val) {
                    setState(() => _showHistory = val.first);
                    _loadData();
                  },
                ),
                FilledButton.icon(
                  onPressed: _openCreateResidencyModal,
                  icon: const Icon(Icons.person_add, size: 16),
                  label: const Text('Ghi nhận vào ở'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF263852),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFCBD5E1)),
            borderRadius: BorderRadius.circular(10),
          ),
          child: _residencies.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Chưa có bản ghi cư trú nào trong phạm vi đã chọn.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF64748B)),
                  ),
                )
              : Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: const BoxDecoration(
                        color: Color(0xFFE2E8F0),
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(9),
                        ),
                      ),
                      child: const Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: Text(
                              'Cư dân',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              'Số điện thoại',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              'Loại cư trú',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              'Ngày vào / ra',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              'Thao tác',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ..._residencies.map(
                      (item) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: const BoxDecoration(
                          border: Border(
                            top: BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: Text(item.resident?.fullName ?? '-'),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(item.resident?.phoneNumber ?? '-'),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(
                                formatResidencyType(item.residencyType),
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(
                                item.moveOutDate == null
                                    ? '${item.moveInDate} · Đang ở'
                                    : '${item.moveInDate} → ${item.moveOutDate}',
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: item.isCurrent && item.resident != null
                                  ? Wrap(
                                      spacing: 4,
                                      children: [
                                        TextButton(
                                          onPressed: () =>
                                              _openEditResidentModal(item),
                                          child: const Text('Sửa'),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              _openMoveOutModal(item),
                                          style: TextButton.styleFrom(
                                            foregroundColor: const Color(
                                              0xFFDC2626,
                                            ),
                                          ),
                                          child: const Text('Ra ở'),
                                        ),
                                      ],
                                    )
                                  : const Text(
                                      'Đã kết thúc',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF94A3B8),
                                      ),
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildStatusHistorySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Lịch sử trạng thái mua bán & bàn giao',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1E293B),
          ),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: _statusHistory.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(18),
                  child: Text(
                    'Chưa có lịch sử cập nhật trạng thái mua bán / bàn giao.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                  ),
                )
              : Column(
                  children: _statusHistory
                      .map(
                        (h) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: const BoxDecoration(
                            border: Border(
                              top: BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  '${h.changeTypeLabel}: ${h.statusLabel(h.previousStatus)} → ${h.statusLabel(h.newStatus)}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF1E293B),
                                  ),
                                ),
                              ),
                              Text(
                                _formatHistoryDate(h.changedAt),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                ),
        ),
      ],
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _error!,
            style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 14),
          ),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: _loadData, child: const Text('Thử lại')),
        ],
      ),
    );
  }

  String _formatHistoryDate(String value) {
    final date = DateTime.tryParse(value)?.toLocal();
    if (date == null) return 'Chưa xác định';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(date.day)}/${two(date.month)}/${date.year} '
        '${two(date.hour)}:${two(date.minute)}';
  }
}

class _ApartmentStatusModal extends StatefulWidget {
  final ApiClient apiClient;
  final ApartmentDetail apartment;

  const _ApartmentStatusModal({
    required this.apiClient,
    required this.apartment,
  });

  @override
  State<_ApartmentStatusModal> createState() => _ApartmentStatusModalState();
}

class _ApartmentStatusModalState extends State<_ApartmentStatusModal> {
  bool _editHandover = false;
  late String _saleStatus;
  late String _handoverStatus;
  bool _submitting = false;
  bool _conflict = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _saleStatus = widget.apartment.saleStatus == 'SOLD' ? 'UNSOLD' : 'SOLD';
    _handoverStatus = widget.apartment.handoverStatus == 'HANDED_OVER'
        ? 'NOT_HANDED_OVER'
        : 'HANDED_OVER';
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _conflict = false;
      _error = null;
    });

    final body = _editHandover
        ? <String, dynamic>{
            'handoverStatus': _handoverStatus,
            'expected': widget.apartment.handoverStatus,
          }
        : <String, dynamic>{
            'saleStatus': _saleStatus,
            'expected': widget.apartment.saleStatus,
          };

    try {
      await widget.apiClient.post(
        '/apartments/${widget.apartment.id}/status',
        body: body,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        if (e.code == 'STATUS_CHANGED') {
          _conflict = true;
          _error = 'Trạng thái căn hộ đã thay đổi. Vui lòng tải lại trước khi cập nhật.';
        } else if (e.code == 'SAME_STATUS') {
          _error = 'Trạng thái mới trùng với trạng thái hiện tại.';
        } else {
          _error = 'Không thể cập nhật trạng thái căn hộ. Vui lòng thử lại.';
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không thể cập nhật trạng thái căn hộ.');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.apartment;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Cập nhật trạng thái — Căn ${d.apartmentNumber}',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Hiện tại: ${formatSaleStatus(d.saleStatus)} · ${formatHandoverStatus(d.handoverStatus)}',
                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 14),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Trạng thái bán')),
                  ButtonSegment(
                    value: true,
                    label: Text('Trạng thái bàn giao'),
                  ),
                ],
                selected: {_editHandover},
                onSelectionChanged: (s) {
                  setState(() {
                    _editHandover = s.first;
                    _error = null;
                    _conflict = false;
                  });
                },
              ),
              const SizedBox(height: 14),
              if (!_editHandover)
                DropdownButtonFormField<String>(
                  initialValue: _saleStatus,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Trạng thái bán mới *',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(value: 'UNSOLD', child: Text('Chưa bán')),
                    DropdownMenuItem(value: 'SOLD', child: Text('Đã bán')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _saleStatus = v);
                  },
                )
              else
                DropdownButtonFormField<String>(
                  initialValue: _handoverStatus,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Trạng thái bàn giao mới *',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'NOT_HANDED_OVER',
                      child: Text('Chưa bàn giao'),
                    ),
                    DropdownMenuItem(
                      value: 'HANDED_OVER',
                      child: Text('Đã bàn giao'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _handoverStatus = v);
                  },
                ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFFCA5A5)),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      color: Color(0xFFB91C1C),
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).pop(_conflict),
                    child: Text(_conflict ? 'Tải lại chi tiết' : 'Hủy'),
                  ),
                  if (!_conflict)
                    FilledButton(
                      onPressed: _submitting ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF263852),
                      ),
                      child: Text(
                        _submitting ? 'Đang lưu...' : 'Lưu trạng thái',
                      ),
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
