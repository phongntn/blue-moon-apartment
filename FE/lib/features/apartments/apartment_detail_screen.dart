import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import '../../core/date_formatters.dart';
import '../../core/widgets/segmented_tab_bar.dart';
import 'apartment_models.dart';
import 'apartment_service.dart';

class ApartmentDetailScreen extends StatefulWidget {
  final ApiClient apiClient;
  final String apartmentId;
  final String apartmentTitle;

  const ApartmentDetailScreen({
    super.key,
    required this.apiClient,
    required this.apartmentId,
    required this.apartmentTitle,
  });

  @override
  State<ApartmentDetailScreen> createState() => _ApartmentDetailScreenState();
}

class _ApartmentDetailScreenState extends State<ApartmentDetailScreen> {
  late final ApartmentService _apartmentService;
  bool _loading = true;
  int _tabIndex = 0; // 0 = Đang cư trú, 1 = Lịch sử cư trú, 2 = Trạng thái
  String? _error;
  bool _accessRevoked = false;

  ApartmentDetail? _detail;
  List<ResidencyItem> _residencies = const [];

  bool _loadingStatusHistory = false;
  bool _statusHistoryLoaded = false;
  String? _statusHistoryError;
  List<ApartmentStatusHistoryItem> _statusHistory = const [];

  @override
  void initState() {
    super.initState();
    _apartmentService = ApartmentService(widget.apiClient);
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
      _accessRevoked = false;
    });

    try {
      final scope = _tabIndex == 1 ? 'all' : 'current';
      final results = await Future.wait([
        _apartmentService.getApartmentDetail(widget.apartmentId),
        _apartmentService.getResidencies(widget.apartmentId, scope: scope),
      ]);

      if (!mounted) return;
      setState(() {
        _detail = results[0] as ApartmentDetail;
        _residencies = results[1] as List<ResidencyItem>;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 404) {
        setState(() {
          _accessRevoked = true;
          _error = 'Bạn không còn quyền xem căn hộ này.';
        });
      } else {
        setState(() => _error = e.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không thể tải chi tiết căn hộ.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadStatusHistory() async {
    setState(() {
      _loadingStatusHistory = true;
      _statusHistoryError = null;
    });

    try {
      final history = await _apartmentService.getStatusHistory(
        widget.apartmentId,
      );
      if (!mounted) return;
      setState(() {
        _statusHistory = history;
        _statusHistoryLoaded = true;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 404) {
        setState(() {
          _accessRevoked = true;
          _error = 'Bạn không còn quyền xem căn hộ này.';
        });
      } else {
        setState(() => _statusHistoryError = e.message);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _statusHistoryError = 'Không thể tải lịch sử trạng thái căn hộ.',
        );
      }
    } finally {
      if (mounted) setState(() => _loadingStatusHistory = false);
    }
  }

  Future<void> _openEditResidentSheet(ResidencyItem residency) async {
    final updated = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _EditResidentSheet(
        apartmentService: _apartmentService,
        apartmentId: widget.apartmentId,
        residency: residency,
      ),
    );
    if (updated == true && mounted) {
      _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text('Chi tiết Căn hộ ${widget.apartmentTitle}'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1E293B),
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _buildErrorView()
          : RefreshIndicator(
              onRefresh: _tabIndex == 2 ? _loadStatusHistory : _loadData,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                children: [
                  if (_detail != null) _buildInfoCard(_detail!),
                  const SizedBox(height: 16),
                  _buildSegmentedTabs(),
                  const SizedBox(height: 14),
                  if (_tabIndex == 2)
                    ..._buildStatusHistoryContent()
                  else if (_residencies.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Text(
                        'Chưa có dữ liệu cư trú.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Color(0xFF64748B)),
                      ),
                    )
                  else
                    ..._residencies.map(_buildResidencyCard),
                ],
              ),
            ),
    );
  }

  Widget _buildInfoCard(ApartmentDetail d) {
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
          Text(
            'Căn hộ ${d.apartmentNumber}'
            '${d.building != null && d.building!.isNotEmpty ? ' (Tòa ${d.building})' : ''}'
            ' · ${d.handoverStatusLabel}',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Tầng ${d.floorNumber} · Diện tích: ${d.area} m²'
            '${d.bedroomCount != null ? ' · ${d.bedroomCount} PN' : ''}',
            style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 4),
          Text(
            'Trạng thái mua bán: ${d.saleStatusLabel}',
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentedTabs() {
    return SegmentedTabBar(
      labels: const ['Đang cư trú', 'Lịch sử cư trú', 'Trạng thái'],
      selectedIndex: _tabIndex,
      onChanged: (index) {
        if (_tabIndex == index) return;
        final prevTab = _tabIndex;
        setState(() => _tabIndex = index);
        if (index == 2) {
          if (!_statusHistoryLoaded && !_loadingStatusHistory) {
            _loadStatusHistory();
          }
        } else if (prevTab != index) {
          _loadData();
        }
      },
    );
  }

  List<Widget> _buildStatusHistoryContent() {
    if (_loadingStatusHistory) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }

    if (_statusHistoryError != null) {
      return [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF2F2),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFDC2626)),
          ),
          child: Column(
            children: [
              Text(
                _statusHistoryError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 13),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: _loadStatusHistory,
                child: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      ];
    }

    if (_statusHistory.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 28),
          child: Text(
            'Chưa có lịch sử thay đổi trạng thái.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF64748B)),
          ),
        ),
      ];
    }

    return _statusHistory.map((item) {
      final prevLabel = item.formatStatusLabel(item.previousStatus);
      final nextLabel = item.formatStatusLabel(item.newStatus);
      return Card(
        margin: const EdgeInsets.only(bottom: 10),
        elevation: 0,
        color: const Color(0xFFF8FAFC),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        child: ListTile(
          leading: const CircleAvatar(
            backgroundColor: Color(0xFFE2E8F0),
            child: Icon(Icons.history, color: Color(0xFF263852)),
          ),
          title: Text(
            item.changeTypeLabel,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            '$prevLabel → $nextLabel\n${formatDateTime(item.changedAt)}',
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          isThreeLine: true,
        ),
      );
    }).toList();
  }

  Widget _buildResidencyCard(ResidencyItem item) {
    final r = item.resident;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      child: ListTile(
        leading: const Icon(Icons.person_outline, color: Color(0xFF263852)),
        title: Text(
          r != null ? r.fullName : 'Cư dân trước đây (ẩn theo quyền)',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${r?.phoneNumber ?? 'Chưa có SĐT'} · ${item.residencyTypeLabel}\n'
          'Vào: ${formatDateString(item.moveInDate)}'
          '${item.moveOutDate != null ? ' · Ra: ${formatDateString(item.moveOutDate!)}' : ''}',
          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
        ),
        isThreeLine: true,
        trailing: (r != null && item.isCurrent)
            ? OutlinedButton(
                onPressed: () => _openEditResidentSheet(item),
                child: const Text('Sửa'),
              )
            : null,
      ),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline, size: 48, color: Color(0xFFDC2626)),
            const SizedBox(height: 12),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _accessRevoked
                  ? () => Navigator.of(context).pop()
                  : _loadData,
              child: Text(_accessRevoked ? 'Quay về trang chủ' : 'Thử lại'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditResidentSheet extends StatefulWidget {
  final ApartmentService apartmentService;
  final String apartmentId;
  final ResidencyItem residency;

  const _EditResidentSheet({
    required this.apartmentService,
    required this.apartmentId,
    required this.residency,
  });

  @override
  State<_EditResidentSheet> createState() => _EditResidentSheetState();
}

class _EditResidentSheetState extends State<_EditResidentSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late String _residencyType;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final resident = widget.residency.resident!;
    _nameCtrl = TextEditingController(text: resident.fullName);
    _phoneCtrl = TextEditingController(text: resident.phoneNumber ?? '');
    _residencyType = widget.residency.residencyType;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await widget.apartmentService.updateResident(
        apartmentId: widget.apartmentId,
        residentId: widget.residency.resident!.id,
        fullName: _nameCtrl.text,
        phoneNumber: _phoneCtrl.text,
        residencyType: _residencyType == widget.residency.residencyType
            ? null
            : _residencyType,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.detailedMessage);
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể lưu thay đổi.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 24 + bottomInset),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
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
            const Text(
              'Cập nhật thông tin cư dân',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            const Text(
              'Cập nhật họ tên, số điện thoại và loại cư trú của người đang ở.',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[
              Text(
                _error!,
                style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 12),
              ),
              const SizedBox(height: 10),
            ],
            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Họ và tên *',
                border: OutlineInputBorder(),
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Họ tên không được để trống.'
                  : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Số điện thoại',
                helperText: 'Xóa trắng ô này nếu muốn xóa số điện thoại.',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _residencyType,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Loại cư trú',
                border: OutlineInputBorder(),
              ),
              items: {...residencyTypes, widget.residency.residencyType}
                  .map(
                    (t) => DropdownMenuItem(
                      value: t,
                      child: Text(formatResidencyType(t)),
                    ),
                  )
                  .toList(),
              onChanged: _saving
                  ? null
                  : (value) {
                      if (value != null) setState(() => _residencyType = value);
                    },
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(false),
                    child: const Text('Hủy'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF263852),
                    ),
                    child: Text(_saving ? 'Đang lưu...' : 'Lưu thay đổi'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
