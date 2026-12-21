import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../apartments/apartment_models.dart';
import 'utility_modals.dart';
import 'utility_models.dart';

const _allApartments = 'all';

enum _ReadingSort {
  newest('Kỳ mới nhất'),
  oldest('Kỳ cũ nhất'),
  apartmentAsc('Căn hộ A–Z'),
  apartmentDesc('Căn hộ Z–A'),
  consumptionDesc('Tiêu thụ giảm (theo loại)'),
  consumptionAsc('Tiêu thụ tăng (theo loại)'),
  chargeDesc('Tạm tính giảm dần'),
  chargeAsc('Tạm tính tăng dần');

  const _ReadingSort(this.label);
  final String label;
}

class _ReadingRow {
  const _ReadingRow(this.apartment, this.reading);

  final ApartmentSummary? apartment;
  final UtilityReading? reading;

  String get apartmentNumber =>
      apartment?.apartmentNumber ?? '#${reading!.apartmentId}';
}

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
  _ReadingSort _readingSort = _ReadingSort.newest;
  int _readingsRequest = 0;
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
    await Future.wait([_loadApartmentsAndReadings(), _loadFeeTypes()]);
  }

  Future<void> _loadApartmentsAndReadings() async {
    setState(() {
      _loadingReadings = true;
      _readingsError = null;
    });

    try {
      final res = await widget.apiClient.get('/apartments');
      final raw = (res['data'] as List<dynamic>?) ?? const [];
      final apts =
          raw
              .map((e) => ApartmentSummary.fromJson(e as Map<String, dynamic>))
              .toList()
            ..sort((a, b) => a.apartmentNumber.compareTo(b.apartmentNumber));
      if (!mounted) return;
      setState(() {
        _apartments = apts;
        if (!apts.any((a) => a.id == _selectedApartmentId)) {
          _selectedApartmentId = null;
        }
      });

      await _fetchReadings();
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
    final request = ++_readingsRequest;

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
      final path = aptId == null
          ? '/utility-readings'
          : '/apartments/$aptId/utility-readings';
      final res = await widget.apiClient.get('$path$query');
      final raw = (res['data'] as List<dynamic>?) ?? const [];
      final list = raw
          .map((e) => UtilityReading.fromJson(e as Map<String, dynamic>))
          .toList();
      if (!mounted || request != _readingsRequest) return;
      setState(() => _readings = list);
    } on ApiException catch (e) {
      if (mounted && request == _readingsRequest) {
        setState(() => _readingsError = e.message);
      }
    } catch (_) {
      if (mounted && request == _readingsRequest) {
        setState(() => _readingsError = 'Không thể tải chỉ số điện nước.');
      }
    } finally {
      if (mounted && request == _readingsRequest) {
        setState(() => _loadingReadings = false);
      }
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
      final list = raw
          .map((e) => FeeType.fromJson(e as Map<String, dynamic>))
          .toList();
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

  Future<void> _openRecordModal({ApartmentSummary? apartment}) async {
    final apt = apartment ?? _currentApartment ?? _apartments.firstOrNull;
    if (apt == null) return;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => RecordUtilityReadingModal(
        apiClient: widget.apiClient,
        apartmentId: apt.id,
        apartmentNumber: apt.apartmentNumber,
        apartments: apartment == null && _selectedApartmentId == null
            ? _apartments
            : const [],
      ),
    );
    if (saved == true && mounted) _fetchReadings();
  }

  Future<void> _openEditReadingModal(
    UtilityReading r,
    String apartmentNumber,
  ) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => EditUtilityReadingModal(
        apiClient: widget.apiClient,
        apartmentId: r.apartmentId,
        apartmentNumber: apartmentNumber,
        reading: r,
      ),
    );
    if (saved == true && mounted) _fetchReadings();
  }

  Future<void> _openCreateRateModal(FeeType ft) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          CreateFeeRateModal(apiClient: widget.apiClient, feeType: ft),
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
                  ButtonSegment(value: true, label: Text('Biểu phí dịch vụ')),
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
                  key: ValueKey(_selectedApartmentId),
                  initialValue: _selectedApartmentId ?? _allApartments,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Căn hộ',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: _allApartments,
                      child: Text('Tất cả căn hộ'),
                    ),
                    for (final a in _apartments)
                      DropdownMenuItem(
                        value: a.id,
                        child: Text(
                          'Căn ${a.apartmentNumber} (T${a.floorNumber})',
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setState(
                        () => _selectedApartmentId = v == _allApartments
                            ? null
                            : v,
                      );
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
              SizedBox(
                width: 210,
                child: DropdownButtonFormField<_ReadingSort>(
                  initialValue: _readingSort,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Sắp xếp',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final sort in _ReadingSort.values)
                      DropdownMenuItem(value: sort, child: Text(sort.label)),
                  ],
                  onChanged: (sort) {
                    if (sort != null) setState(() => _readingSort = sort);
                  },
                ),
              ),
              OutlinedButton.icon(
                onPressed: _loadingReadings ? null : _loadApartmentsAndReadings,
                icon: const Icon(Icons.search, size: 16),
                label: const Text('Lọc / Làm mới'),
              ),
              FilledButton.icon(
                onPressed: _apartments.isEmpty ? null : _openRecordModal,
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

  int _compareRows(_ReadingRow a, _ReadingRow b) {
    final byApartment = a.apartmentNumber.compareTo(b.apartmentNumber);
    if (_readingSort == _ReadingSort.apartmentAsc && byApartment != 0) {
      return byApartment;
    }
    if (_readingSort == _ReadingSort.apartmentDesc && byApartment != 0) {
      return -byApartment;
    }

    final first = a.reading;
    final second = b.reading;
    if (first == null || second == null) {
      if (first == null && second == null) return byApartment;
      return first == null ? 1 : -1;
    }

    final byPeriod = second.period.compareTo(first.period);
    final byType = first.utilityType.compareTo(second.utilityType);
    final result = switch (_readingSort) {
      _ReadingSort.newest => byPeriod,
      _ReadingSort.oldest => -byPeriod,
      _ReadingSort.apartmentAsc || _ReadingSort.apartmentDesc => byApartment,
      _ReadingSort.consumptionDesc =>
        byType != 0
            ? byType
            : _consumptionUnits(second).compareTo(_consumptionUnits(first)),
      _ReadingSort.consumptionAsc =>
        byType != 0
            ? byType
            : _consumptionUnits(first).compareTo(_consumptionUnits(second)),
      _ReadingSort.chargeDesc => _compareCharge(
        first,
        second,
        descending: true,
      ),
      _ReadingSort.chargeAsc => _compareCharge(
        first,
        second,
        descending: false,
      ),
    };
    if (result != 0) return result;
    if (byApartment != 0) return byApartment;
    if (byPeriod != 0) return byPeriod;
    return byType;
  }

  BigInt _consumptionUnits(UtilityReading reading) {
    final parts = reading.consumption.split('.');
    final fraction = parts.length == 2 ? parts[1].padRight(3, '0') : '000';
    return BigInt.parse('${parts[0]}$fraction');
  }

  int _compareCharge(
    UtilityReading a,
    UtilityReading b, {
    required bool descending,
  }) {
    final first = a.charge == null ? null : BigInt.parse(a.charge!.amount);
    final second = b.charge == null ? null : BigInt.parse(b.charge!.amount);
    if (first == null || second == null) {
      if (first == null && second == null) return 0;
      return first == null ? 1 : -1;
    }
    return descending ? second.compareTo(first) : first.compareTo(second);
  }

  Widget _buildReadingsTable() {
    if (_apartments.isEmpty && _readings.isEmpty) {
      return const Center(child: Text('Chưa có căn hộ nào trong hệ thống.'));
    }
    final showAll = _selectedApartmentId == null;
    final byId = {for (final a in _apartments) a.id: a};
    final withReadings = _readings.map((r) => r.apartmentId).toSet();
    final withoutReadings = _apartments.where(
      (a) => !withReadings.contains(a.id),
    );
    final rows = [
      for (final r in _readings) _ReadingRow(byId[r.apartmentId], r),
      if (showAll)
        for (final a in withoutReadings) _ReadingRow(a, null),
    ]..sort(_compareRows);
    if (rows.isEmpty) {
      return const Center(
        child: Text('Chưa có chỉ số điện/nước phù hợp cho căn hộ này.'),
      );
    }

    final headers = [
      if (showAll) 'Căn hộ',
      'Kỳ',
      'Dịch vụ',
      'Số cũ',
      'Số mới',
      'Tiêu thụ',
      'Tạm tính (đ)',
      'Trạng thái',
      'Thao tác',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showAll) ...[
          Text(
            '${_apartments.length} căn hộ · ${_readings.length} chỉ số · '
            '${withoutReadings.length} căn chưa có chỉ số phù hợp',
            style: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
          ),
          const SizedBox(height: 10),
        ],
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final minWidth = showAll ? 1040.0 : 900.0;
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: constraints.maxWidth < minWidth
                      ? minWidth
                      : constraints.maxWidth,
                  height: constraints.maxHeight,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: const BoxDecoration(
                            color: Color(0xFFE2E8F0),
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(9),
                            ),
                          ),
                          child: Row(
                            children: [
                              for (final label in headers)
                                Expanded(
                                  child: Text(
                                    label,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: ListView.separated(
                            itemCount: rows.length,
                            separatorBuilder: (_, _) => const Divider(
                              height: 1,
                              color: Color(0xFFE2E8F0),
                            ),
                            itemBuilder: (context, idx) =>
                                _buildReadingRow(rows[idx], showAll),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildReadingRow(_ReadingRow row, bool showApartment) {
    final reading = row.reading;
    final locked = reading?.locked == true;
    final cells = <Widget>[
      if (showApartment)
        Text(
          row.apartmentNumber,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      Text(
        reading?.period ?? '—',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      Text(
        reading == null
            ? '—'
            : reading.utilityType == 'ELECTRICITY'
            ? 'Điện (${reading.unit})'
            : 'Nước (${reading.unit})',
      ),
      Text(reading?.previousReading ?? '—'),
      Text(reading?.currentReading ?? '—'),
      Text(reading == null ? '—' : '${reading.consumption} ${reading.unit}'),
      Text(
        reading == null
            ? '—'
            : reading.charge == null
            ? 'Chưa có giá'
            : '${reading.charge!.amount} đ',
      ),
      Text(
        reading == null
            ? 'Chưa có chỉ số'
            : locked
            ? 'Đã khóa (HĐ)'
            : 'Có thể sửa',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: reading == null
              ? const Color(0xFF64748B)
              : locked
              ? const Color(0xFFB91C1C)
              : const Color(0xFF15803D),
        ),
      ),
      if (locked)
        const Text(
          'Đã khóa',
          style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
        )
      else
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: reading == null
                ? () => _openRecordModal(apartment: row.apartment)
                : () => _openEditReadingModal(reading, row.apartmentNumber),
            child: Text(reading == null ? 'Ghi' : 'Sửa'),
          ),
        ),
    ];
    return Padding(
      key: ValueKey(reading?.id ?? 'missing-${row.apartment?.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(children: [for (final cell in cells) Expanded(child: cell)]),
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
            onPressed: _loadApartmentsAndReadings,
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
