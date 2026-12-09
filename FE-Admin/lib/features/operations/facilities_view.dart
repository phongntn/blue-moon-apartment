import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import 'operations_models.dart';

class FacilitiesView extends StatefulWidget {
  final ApiClient apiClient;
  const FacilitiesView({super.key, required this.apiClient});

  @override
  State<FacilitiesView> createState() => _FacilitiesViewState();
}

class _FacilitiesViewState extends State<FacilitiesView> {
  bool _loading = true;
  String? _error;
  String? _filterStatus;
  String? _filterType;
  List<FacilityItem> _facilities = const [];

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

    final params = <String, String>{};
    if (_filterStatus != null) params['status'] = _filterStatus!;
    if (_filterType != null) params['type'] = _filterType!;
    final query =
        params.isEmpty ? '' : '?${Uri(queryParameters: params).query}';

    try {
      final res = await widget.apiClient.get('/facilities$query');
      final raw = (res['data'] as List<dynamic>?) ?? const [];
      if (!mounted) return;
      setState(() {
        _facilities = raw
            .map((e) => FacilityItem.fromJson(e as Map<String, dynamic>))
            .toList();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không thể tải danh sách cơ sở vật chất.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openCreateModal() async {
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CreateFacilityModal(apiClient: widget.apiClient),
    );
    if (created == true && mounted) {
      _fetchFacilities();
    }
  }

  Future<void> _openDetailModal(FacilityItem item) async {
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _FacilityDetailModal(
        apiClient: widget.apiClient,
        facilityId: item.id,
      ),
    );
    if (changed == true && mounted) {
      _fetchFacilities();
    }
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
                    'Quản lý Cơ sở vật chất',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Theo dõi thiết bị kỹ thuật, tình trạng vận hành và lịch sử bảo trì (FAC-01).',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _loading ? null : _fetchFacilities,
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('Làm mới'),
                  ),
                  FilledButton.icon(
                    onPressed: _openCreateModal,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF1E3A5F),
                    ),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Thêm thiết bị'),
                  ),
                ],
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
                  width: 220,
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
                      DropdownMenuItem(
                        value: 'OPERATIONAL',
                        child: Text('OPERATIONAL (Hoạt động)'),
                      ),
                      DropdownMenuItem(
                        value: 'MAINTENANCE',
                        child: Text('MAINTENANCE (Bảo trì)'),
                      ),
                      DropdownMenuItem(
                        value: 'BROKEN',
                        child: Text('BROKEN (Hỏng)'),
                      ),
                      DropdownMenuItem(
                        value: 'OUT_OF_SERVICE',
                        child: Text('OUT_OF_SERVICE (Ngừng)'),
                      ),
                    ],
                    onChanged: (v) {
                      setState(() => _filterStatus = v);
                      _fetchFacilities();
                    },
                  ),
                ),
                SizedBox(
                  width: 230,
                  child: DropdownButtonFormField<String?>(
                    initialValue: _filterType,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Loại thiết bị',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: null, child: Text('Tất cả')),
                      DropdownMenuItem(
                        value: 'ELEVATOR',
                        child: Text('ELEVATOR (Thang máy)'),
                      ),
                      DropdownMenuItem(
                        value: 'WATER_PUMP',
                        child: Text('WATER_PUMP (Bơm nước)'),
                      ),
                      DropdownMenuItem(
                        value: 'GENERATOR',
                        child: Text('GENERATOR (Máy phát điện)'),
                      ),
                      DropdownMenuItem(
                        value: 'FIRE_SAFETY',
                        child: Text('FIRE_SAFETY (PCCC)'),
                      ),
                      DropdownMenuItem(
                        value: 'CAMERA',
                        child: Text('CAMERA (An ninh)'),
                      ),
                      DropdownMenuItem(
                        value: 'LIGHTING',
                        child: Text('LIGHTING (Chiếu sáng)'),
                      ),
                      DropdownMenuItem(
                        value: 'OTHER',
                        child: Text('OTHER (Khác)'),
                      ),
                    ],
                    onChanged: (v) {
                      setState(() => _filterType = v);
                      _fetchFacilities();
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFCA5A5)),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 13),
                ),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _facilities.isEmpty
                    ? const Center(
                        child: Text(
                          'Chưa có thiết bị cơ sở vật chất phù hợp.',
                          style: TextStyle(color: Color(0xFF64748B)),
                        ),
                      )
                    : ListView.separated(
                        itemCount: _facilities.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final item = _facilities[index];
                          return _FacilityCard(
                            item: item,
                            onTap: () => _openDetailModal(item),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class _FacilityCard extends StatelessWidget {
  final FacilityItem item;
  final VoidCallback onTap;

  const _FacilityCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final badge = _facilityStatusStyle(item.status);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        item.code,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1E3A5F),
                        ),
                      ),
                    ),
                    Text(
                      item.name,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Loại: ${item.type} · Vị trí: ${item.location}'
                  '${item.installedOn != null ? ' · Lắp đặt: ${item.installedOn}' : ''}',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
                if (item.lastChange?.note != null &&
                    item.lastChange!.note!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Ghi chú gần nhất (${item.lastChange!.changedByName}): ${item.lastChange!.note}',
                    style:
                        const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                  ),
                ],
              ],
            ),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badge.$1,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    item.status,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: badge.$2,
                    ),
                  ),
                ),
                const Icon(
                  Icons.chevron_right,
                  color: Color(0xFF94A3B8),
                  size: 20,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CreateFacilityModal extends StatefulWidget {
  final ApiClient apiClient;
  const _CreateFacilityModal({required this.apiClient});

  @override
  State<_CreateFacilityModal> createState() => _CreateFacilityModalState();
}

class _CreateFacilityModalState extends State<_CreateFacilityModal> {
  final _codeCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _installedOnCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  String _type = 'ELEVATOR';
  String _status = 'OPERATIONAL';
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    _locationCtrl.dispose();
    _installedOnCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _codeCtrl.text.trim();
    final name = _nameCtrl.text.trim();
    final location = _locationCtrl.text.trim();
    final installedOn = _installedOnCtrl.text.trim();
    final note = _noteCtrl.text.trim();

    if (code.isEmpty || name.isEmpty || location.isEmpty) {
      setState(() => _error = 'Vui lòng nhập đủ mã, tên thiết bị và vị trí.');
      return;
    }
    if ((_status == 'BROKEN' || _status == 'OUT_OF_SERVICE') && note.isEmpty) {
      setState(
        () => _error =
            'Trạng thái BROKEN / OUT_OF_SERVICE yêu cầu nhập ghi chú mô tả.',
      );
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final body = <String, dynamic>{
      'code': code,
      'name': name,
      'type': _type,
      'location': location,
      'status': _status,
    };
    if (installedOn.isNotEmpty) body['installedOn'] = installedOn;
    if (note.isNotEmpty) body['note'] = note;

    try {
      await widget.apiClient.post('/facilities', body: body);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.code == 'FACILITY_CODE_USED'
              ? 'Mã thiết bị "$code" đã tồn tại.'
              : e.message;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể tạo thiết bị mới.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Thêm thiết bị Cơ sở vật chất',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 14),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Container(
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
                  ),
                TextField(
                  controller: _codeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Mã thiết bị *',
                    hintText: 'VD: ELEV-A2',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Tên thiết bị *',
                    hintText: 'VD: Thang máy A2',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _type,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Loại thiết bị *',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(value: 'ELEVATOR', child: Text('ELEVATOR')),
                    DropdownMenuItem(
                      value: 'WATER_PUMP',
                      child: Text('WATER_PUMP'),
                    ),
                    DropdownMenuItem(
                      value: 'GENERATOR',
                      child: Text('GENERATOR'),
                    ),
                    DropdownMenuItem(
                      value: 'FIRE_SAFETY',
                      child: Text('FIRE_SAFETY'),
                    ),
                    DropdownMenuItem(value: 'CAMERA', child: Text('CAMERA')),
                    DropdownMenuItem(value: 'LIGHTING', child: Text('LIGHTING')),
                    DropdownMenuItem(value: 'OTHER', child: Text('OTHER')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _type = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _locationCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Vị trí lắp đặt *',
                    hintText: 'VD: Sảnh Tháp A',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _installedOnCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Ngày lắp đặt (YYYY-MM-DD, tùy chọn)',
                    hintText: '2025-01-15',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _status,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Trạng thái ban đầu',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'OPERATIONAL',
                      child: Text('OPERATIONAL'),
                    ),
                    DropdownMenuItem(
                      value: 'MAINTENANCE',
                      child: Text('MAINTENANCE'),
                    ),
                    DropdownMenuItem(value: 'BROKEN', child: Text('BROKEN')),
                    DropdownMenuItem(
                      value: 'OUT_OF_SERVICE',
                      child: Text('OUT_OF_SERVICE'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _status = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _noteCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Ghi chú ban đầu',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 18),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 10,
                  children: [
                    TextButton(
                      onPressed:
                          _submitting ? null : () => Navigator.pop(context, false),
                      child: const Text('Hủy'),
                    ),
                    FilledButton(
                      onPressed: _submitting ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF1E3A5F),
                      ),
                      child: Text(_submitting ? 'Đang lưu...' : 'Tạo thiết bị'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FacilityDetailModal extends StatefulWidget {
  final ApiClient apiClient;
  final String facilityId;

  const _FacilityDetailModal({
    required this.apiClient,
    required this.facilityId,
  });

  @override
  State<_FacilityDetailModal> createState() => _FacilityDetailModalState();
}

class _FacilityDetailModalState extends State<_FacilityDetailModal> {
  bool _loading = true;
  bool _submitting = false;
  bool _dirty = false;
  String? _error;
  FacilityItem? _facility;

  String _nextStatus = 'OPERATIONAL';
  final _noteCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.apiClient.get('/facilities/${widget.facilityId}');
      final data = FacilityItem.fromJson(res['data'] as Map<String, dynamic>);
      if (!mounted) return;
      setState(() {
        _facility = data;
        _nextStatus = data.status;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể tải chi tiết thiết bị.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _updateStatus() async {
    final current = _facility;
    if (current == null) return;

    final note = _noteCtrl.text.trim();
    if (_nextStatus == current.status) {
      setState(
        () => _error = 'Vui lòng chọn trạng thái khác với trạng thái hiện tại.',
      );
      return;
    }
    if ((_nextStatus == 'BROKEN' || _nextStatus == 'OUT_OF_SERVICE') &&
        note.isEmpty) {
      setState(
        () => _error =
            'Trạng thái BROKEN hoặc OUT_OF_SERVICE bắt buộc nhập ghi chú.',
      );
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final body = <String, dynamic>{
      'status': _nextStatus,
      'expectedStatus': current.status,
    };
    if (note.isNotEmpty) body['note'] = note;

    try {
      final res = await widget.apiClient.post(
        '/facilities/${current.id}/status',
        body: body,
      );
      final updated =
          FacilityItem.fromJson(res['data'] as Map<String, dynamic>);
      if (!mounted) return;
      setState(() {
        _facility = updated;
        _nextStatus = updated.status;
        _noteCtrl.clear();
        _dirty = true;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'STATUS_CHANGED') {
        setState(() {
          _error =
              'Trạng thái thiết bị đã thay đổi trước đó (409). Đang tải dữ liệu mới...';
        });
        await _loadDetail();
      } else if (e.code == 'SAME_STATUS') {
        setState(() => _error = 'Thiết bị đang ở trạng thái này rồi.');
      } else {
        setState(() => _error = e.message);
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể cập nhật trạng thái.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    _facility == null
                        ? 'Chi tiết thiết bị'
                        : '${_facility!.code} · ${_facility!.name}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context, _dirty),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Divider(),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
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
                ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _facility == null
                        ? const Center(child: Text('Không có dữ liệu.'))
                        : SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Wrap(
                                  spacing: 16,
                                  runSpacing: 8,
                                  children: [
                                    Text('Loại: ${_facility!.type}'),
                                    Text('Vị trí: ${_facility!.location}'),
                                    if (_facility!.installedOn != null)
                                      Text(
                                        'Ngày lắp: ${_facility!.installedOn}',
                                      ),
                                    Text(
                                      'Hiện tại: ${_facility!.status}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: const Color(0xFFE2E8F0),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      const Text(
                                        'Cập nhật trạng thái thiết bị',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      DropdownButtonFormField<String>(
                                        initialValue: _nextStatus,
                                        isExpanded: true,
                                        decoration: const InputDecoration(
                                          isDense: true,
                                          labelText: 'Trạng thái mới',
                                          filled: true,
                                          fillColor: Colors.white,
                                          border: OutlineInputBorder(),
                                        ),
                                        items: const [
                                          DropdownMenuItem(
                                            value: 'OPERATIONAL',
                                            child: Text('OPERATIONAL'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'MAINTENANCE',
                                            child: Text('MAINTENANCE'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'BROKEN',
                                            child: Text('BROKEN'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'OUT_OF_SERVICE',
                                            child: Text('OUT_OF_SERVICE'),
                                          ),
                                        ],
                                        onChanged: (v) {
                                          if (v != null) {
                                            setState(() => _nextStatus = v);
                                          }
                                        },
                                      ),
                                      const SizedBox(height: 10),
                                      TextField(
                                        controller: _noteCtrl,
                                        maxLines: 2,
                                        decoration: const InputDecoration(
                                          isDense: true,
                                          labelText:
                                              'Ghi chú (bắt buộc nếu BROKEN / OUT_OF_SERVICE)',
                                          filled: true,
                                          fillColor: Colors.white,
                                          border: OutlineInputBorder(),
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: FilledButton(
                                          onPressed:
                                              _submitting ? null : _updateStatus,
                                          style: FilledButton.styleFrom(
                                            backgroundColor:
                                                const Color(0xFF1E3A5F),
                                          ),
                                          child: Text(
                                            _submitting
                                                ? 'Đang cập nhật...'
                                                : 'Cập nhật trạng thái',
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 16),
                                const Text(
                                  'Lịch sử thay đổi trạng thái',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                if (_facility!.history.isEmpty)
                                  const Text(
                                    'Chưa có lịch sử ghi nhận.',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF64748B),
                                    ),
                                  )
                                else
                                  ..._facility!.history.map(
                                    (h) => Container(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: const Color(0xFFE2E8F0),
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${h.previousStatus ?? 'Khởi tạo'} -> ${h.newStatus}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 12,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            '${h.changedByName} · ${h.changedAt}',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: Color(0xFF64748B),
                                            ),
                                          ),
                                          if (h.note != null &&
                                              h.note!.isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              h.note!,
                                              style:
                                                  const TextStyle(fontSize: 12),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(context, _dirty),
                  child: const Text('Đóng'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

(Color, Color) _facilityStatusStyle(String status) {
  return switch (status) {
    'OPERATIONAL' => (const Color(0xFFDCFCE7), const Color(0xFF166534)),
    'MAINTENANCE' => (const Color(0xFFFEF3C7), const Color(0xFF92400E)),
    'BROKEN' => (const Color(0xFFFEE2E2), const Color(0xFF991B1B)),
    _ => (const Color(0xFFF1F5F9), const Color(0xFF475569)),
  };
}
