import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import '../apartments/apartment_models.dart';
import 'utility_modals.dart';
import 'utility_models.dart';

class UtilitiesView extends StatefulWidget {
  final ApiClient apiClient;
  const UtilitiesView({super.key, required this.apiClient});

  @override
  State<UtilitiesView> createState() => _UtilitiesViewState();
}

class _UtilitiesViewState extends State<UtilitiesView> {
  bool _showFeeRatesTab = false;

  // Readings state
  bool _loadingReadings = true;
  String? _readingsError;
  List<ApartmentSummary> _apartments = const [];
  String? _selectedApartmentId;
  String? _filterUtilityType;
  final _fromCtrl = TextEditingController();
  final _toCtrl = TextEditingController();
  List<UtilityReading> _readings = const [];

  // Fee types state
  bool _loadingFees = true;
  String? _feesError;
  List<FeeType> _feeTypes = const [];

  @override
  void initState() {
    super.initState();
    _initLoad();
  }

  @override
  void dispose() {
    _fromCtrl.dispose();
    _toCtrl.dispose();
    super.dispose();
  }

  Future<void> _initLoad() async {
    await Future.wait([
      _loadApartmentsAndReadings(),
      _loadFeeTypes(),
    ]);
  }

  Future<void> _loadApartmentsAndReadings() async {
    setState(() {
      _loadingReadings = true;
      _readingsError = null;
    });

    try {
      final res = await widget.apiClient.get('/apartments');
      final raw = (res['data'] as List<dynamic>?) ?? const [];
      final apts = raw
          .map((e) => ApartmentSummary.fromJson(e as Map<String, dynamic>))
          .toList();
      if (!mounted) return;
      setState(() {
        _apartments = apts;
        if (_selectedApartmentId == null && apts.isNotEmpty) {
          _selectedApartmentId = apts.first.id;
        }
      });

      if (_selectedApartmentId != null) {
        await _fetchReadings();
      } else {
        setState(() => _loadingReadings = false);
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _readingsError = e.message;
          _loadingReadings = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _readingsError = 'Không thể tải danh sách căn hộ.';
          _loadingReadings = false;
        });
      }
    }
  }

  Future<void> _fetchReadings() async {
    final aptId = _selectedApartmentId;
    if (aptId == null) return;

    setState(() {
      _loadingReadings = true;
      _readingsError = null;
    });

    final params = <String, String>{};
    if (_filterUtilityType != null) params['utilityType'] = _filterUtilityType!;
    final from = _fromCtrl.text.trim();
    final to = _toCtrl.text.trim();
    if (from.isNotEmpty) params['from'] = from;
    if (to.isNotEmpty) params['to'] = to;

    final query = params.isEmpty
        ? ''
        : '?${Uri(queryParameters: params).query}';

    try {
      final res = await widget.apiClient.get(
        '/apartments/$aptId/utility-readings$query',
      );
      final raw = (res['data'] as List<dynamic>?) ?? const [];
      final list = raw
          .map((e) => UtilityReading.fromJson(e as Map<String, dynamic>))
          .toList();
      if (!mounted) return;
      setState(() => _readings = list);
    } on ApiException catch (e) {
      if (mounted) setState(() => _readingsError = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _readingsError = 'Không thể tải chỉ số điện nước.');
      }
    } finally {
      if (mounted) setState(() => _loadingReadings = false);
    }
  }

  Future<void> _loadFeeTypes() async {
    setState(() {
      _loadingFees = true;
      _feesError = null;
    });

    try {
      final res = await widget.apiClient.get('/fee-types');
      final raw = (res['data'] as List<dynamic>?) ?? const [];
      final list =
          raw.map((e) => FeeType.fromJson(e as Map<String, dynamic>)).toList();
      if (!mounted) return;
      setState(() => _feeTypes = list);
    } on ApiException catch (e) {
      if (mounted) setState(() => _feesError = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _feesError = 'Không thể tải biểu phí.');
      }
    } finally {
      if (mounted) setState(() => _loadingFees = false);
    }
  }

  ApartmentSummary? get _currentApartment {
    for (final a in _apartments) {
      if (a.id == _selectedApartmentId) return a;
    }
    return null;
  }

  Future<void> _openRecordModal() async {
    final apt = _currentApartment;
    if (apt == null) return;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => RecordUtilityReadingModal(
        apiClient: widget.apiClient,
        apartmentId: apt.id,
        apartmentNumber: apt.apartmentNumber,
      ),
    );
    if (saved == true && mounted) _fetchReadings();
  }

  Future<void> _openEditReadingModal(UtilityReading r) async {
    final aptId = _selectedApartmentId;
    if (aptId == null) return;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => EditUtilityReadingModal(
        apiClient: widget.apiClient,
        apartmentId: aptId,
        reading: r,
      ),
    );
    if (saved == true && mounted) _fetchReadings();
  }

  Future<void> _openCreateRateModal(FeeType ft) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CreateFeeRateModal(
        apiClient: widget.apiClient,
        feeType: ft,
      ),
    );
    if (saved == true && mounted) _loadFeeTypes();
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
                    'Điện & Nước — Biểu phí',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Ghi/sửa chỉ số tiêu thụ theo từng căn hộ và quản lý đơn giá dịch vụ.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                ],
              ),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    label: Text('Chỉ số Điện & Nước'),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text('Biểu phí dịch vụ'),
                  ),
                ],
                selected: {_showFeeRatesTab},
                onSelectionChanged: (s) =>
                    setState(() => _showFeeRatesTab = s.first),
              ),
            ],
          ),
          const SizedBox(height: 18),

          Expanded(
            child: _showFeeRatesTab ? _buildFeeTypesTab() : _buildReadingsTab(),
          ),
        ],
      ),
    );
  }

  Widget _buildReadingsTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 210,
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedApartmentId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Căn hộ',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(),
                  ),
                  items: _apartments
                      .map(
                        (a) => DropdownMenuItem(
                          value: a.id,
                          child: Text(
                            'Căn ${a.apartmentNumber} (T${a.floorNumber})',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _selectedApartmentId = v);
                      _fetchReadings();
                    }
                  },
                ),
              ),
              SizedBox(
                width: 170,
                child: DropdownButtonFormField<String?>(
                  initialValue: _filterUtilityType,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Loại dịch vụ',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: null, child: Text('Tất cả')),
                    DropdownMenuItem(value: 'ELECTRICITY', child: Text('Điện')),
                    DropdownMenuItem(value: 'WATER', child: Text('Nước')),
                  ],
                  onChanged: (v) {
                    setState(() => _filterUtilityType = v);
                    _fetchReadings();
                  },
                ),
              ),
              SizedBox(
                width: 120,
                child: TextField(
                  controller: _fromCtrl,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Từ kỳ',
                    hintText: 'YYYY-MM',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              SizedBox(
                width: 120,
                child: TextField(
                  controller: _toCtrl,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Đến kỳ',
                    hintText: 'YYYY-MM',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _loadingReadings ? null : _fetchReadings,
                icon: const Icon(Icons.search, size: 16),
                label: const Text('Lọc / Làm mới'),
              ),
              FilledButton.icon(
                onPressed:
                    _currentApartment == null ? null : _openRecordModal,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Ghi chỉ số kỳ'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF263852),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Expanded(
          child: _loadingReadings
              ? const Center(child: CircularProgressIndicator())
              : _readingsError != null
                  ? _buildReadingsError()
                  : _buildReadingsTable(),
        ),
      ],
    );
  }

  Widget _buildReadingsTable() {
    if (_apartments.isEmpty) {
      return const Center(child: Text('Chưa có căn hộ nào trong hệ thống.'));
    }
    if (_readings.isEmpty) {
      return const Center(
        child: Text(
          'Chưa có chỉ số điện/nước nào cho căn hộ này.',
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
                      Text('Kỳ', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('Dịch vụ',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('Số cũ',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('Số mới',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('Tiêu thụ',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('Tạm tính (đ)',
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
              itemCount: _readings.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, color: Color(0xFFE2E8F0)),
              itemBuilder: (context, idx) {
                final r = _readings[idx];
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
                          r.period,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          r.utilityType == 'ELECTRICITY'
                              ? 'Điện (${r.unit})'
                              : 'Nước (${r.unit})',
                        ),
                      ),
                      Expanded(flex: 2, child: Text(r.previousReading)),
                      Expanded(flex: 2, child: Text(r.currentReading)),
                      Expanded(
                        flex: 2,
                        child: Text('${r.consumption} ${r.unit}'),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          r.charge != null ? '${r.charge!.amount} đ' : 'Chưa có giá',
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          r.locked ? 'Đã khóa (HĐ)' : 'Có thể sửa',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: r.locked
                                ? const Color(0xFFB91C1C)
                                : const Color(0xFF15803D),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: r.locked
                            ? const Text(
                                'Đã khóa',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF94A3B8),
                                ),
                              )
                            : Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                  onPressed: () => _openEditReadingModal(r),
                                  child: const Text('Sửa'),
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

  Widget _buildReadingsError() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _readingsError!,
            style: const TextStyle(color: Color(0xFFB91C1C)),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _fetchReadings,
            child: const Text('Thử lại'),
          ),
        ],
      ),
    );
  }

  Widget _buildFeeTypesTab() {
    if (_loadingFees) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_feesError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_feesError!, style: const TextStyle(color: Color(0xFFB91C1C))),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _loadFeeTypes,
              child: const Text('Thử lại'),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      itemCount: _feeTypes.length,
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (context, idx) {
        final ft = _feeTypes[idx];
        final cur = ft.currentRate;
        return Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${ft.name} (${ft.code})',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      if (ft.description != null)
                        Text(
                          ft.description!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                          ),
                        ),
                    ],
                  ),
                  FilledButton.icon(
                    onPressed: () => _openCreateRateModal(ft),
                    icon: const Icon(Icons.edit_calendar, size: 16),
                    label: const Text('Cập nhật đơn giá'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF263852),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Text(
                  cur != null
                      ? 'Đơn giá hiện hành: ${cur.unitPrice} đ / ${cur.unit} (Áp dụng từ ${cur.effectiveFrom})'
                      : 'Chưa có đơn giá áp dụng cho kỳ hiện tại.',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1E293B),
                  ),
                ),
              ),
              if (ft.rates.isNotEmpty) ...[
                const SizedBox(height: 10),
                const Text(
                  'Lịch sử đơn giá:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 4),
                ...ft.rates.map(
                  (rate) => Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      '• ${rate.unitPrice} đ/${rate.unit} · Từ ${rate.effectiveFrom}'
                      '${rate.effectiveUntil != null ? ' đến trước ${rate.effectiveUntil}' : ' (Đang mở)'}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF475569),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
