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
        widget.apiClient
            .get('/apartments/${widget.apartmentId}/residencies?scope=$scope'),
      ]);

      final detailJson = results[0]['data'] as Map<String, dynamic>;
      final residencyRaw = (results[1]['data'] as List<dynamic>?) ?? const [];

      if (!mounted) return;
      setState(() {
        _detail = ApartmentDetail.fromJson(detailJson);
        _residencies = residencyRaw
            .map((e) => ResidencyItem.fromJson(e as Map<String, dynamic>))
            .toList();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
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
      builder: (_) => OwnershipModal(
        apiClient: widget.apiClient,
        apartment: detail,
      ),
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

  Future<void> _openEditResidentModal(Resident resident) async {
    final updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => EditResidentModal(
        apiClient: widget.apiClient,
        apartmentId: widget.apartmentId,
        resident: resident,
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
                    Text(
                      'ID căn: #${widget.apartmentId} · GET /api/v1/apartments/${widget.apartmentId}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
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
            'Thông tin căn hộ (APT-02)',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '• Số căn: ${d.apartmentNumber} · Tầng: ${d.floorNumber} · Diện tích: ${d.area} m²\n'
            '• Số phòng ngủ: ${d.bedroomCount ?? '-'} · Trạng thái bán: ${d.saleStatus}\n'
            '• Trạng thái bàn giao: ${d.handoverStatus}',
            style: const TextStyle(
              fontSize: 13,
              height: 1.6,
              color: Color(0xFF475569),
            ),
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
            'Chủ sở hữu hiện tại (USER-02)',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 10),
          if (owner != null)
            Text(
              '• Trạng thái: Đã gán chủ\n'
              '• assignmentId (expectedAssignmentId): #${owner.assignmentId}\n'
              '• homeownerAccountId: #${owner.homeownerAccountId}',
              style: const TextStyle(
                fontSize: 13,
                height: 1.6,
                color: Color(0xFF475569),
              ),
            )
          else
            const Text(
              '• Trạng thái: Chưa có chủ (currentOwnership = null)\n'
              '• Bấm nút “Gán chủ lần đầu” ở góc phải để gán cho tài khoản HOMEOWNER đang hoạt động.',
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
              'Hồ sơ Cư trú tại căn (BE-08)',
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
                            child: Text('Cư dân',
                                style: TextStyle(fontWeight: FontWeight.w600)),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text('Số điện thoại',
                                style: TextStyle(fontWeight: FontWeight.w600)),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text('Loại cư trú',
                                style: TextStyle(fontWeight: FontWeight.w600)),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text('Ngày vào / ra',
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
                              child: Text(item.residencyType),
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
                                              _openEditResidentModal(
                                                  item.resident!),
                                          child: const Text('Sửa'),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              _openMoveOutModal(item),
                                          style: TextButton.styleFrom(
                                            foregroundColor:
                                                const Color(0xFFDC2626),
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
}
