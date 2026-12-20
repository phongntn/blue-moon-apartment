import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import '../../core/date_formatters.dart';
import '../../core/widgets/segmented_tab_bar.dart';
import '../apartments/apartment_models.dart';
import 'billing_models.dart';
import 'fee_and_meter_models.dart';

class FeeAndMeterScreen extends StatefulWidget {
  final ApiClient apiClient;
  final List<ApartmentSummary> apartments;

  const FeeAndMeterScreen({
    super.key,
    required this.apiClient,
    required this.apartments,
  });

  @override
  State<FeeAndMeterScreen> createState() => _FeeAndMeterScreenState();
}

class _FeeAndMeterScreenState extends State<FeeAndMeterScreen> {
  int _tabIndex = 0; // 0 = Chỉ số điện nước, 1 = Biểu phí dịch vụ
  String? _selectedApartmentId;
  String _utilityTypeFilter = 'ALL'; // ALL | ELECTRICITY | WATER

  bool _loadingReadings = false;
  String? _readingsError;
  List<MeterReadingItem> _readings = const [];

  bool _loadingFees = true;
  String? _feesError;
  List<FeeTypeItem> _feeTypes = const [];

  @override
  void initState() {
    super.initState();
    if (widget.apartments.isNotEmpty) {
      _selectedApartmentId = widget.apartments.first.id;
      _fetchReadings();
    }
    _fetchFeeTypes();
  }

  Future<void> _fetchReadings() async {
    final aptId = _selectedApartmentId;
    if (aptId == null) return;

    setState(() {
      _loadingReadings = true;
      _readingsError = null;
    });

    try {
      final res = await widget.apiClient.get(
        '/apartments/$aptId/utility-readings',
      );
      final raw = (res['data'] as List<dynamic>?) ?? const [];
      if (!mounted) return;
      setState(() {
        _readings = raw
            .map((e) => MeterReadingItem.fromJson(e as Map<String, dynamic>))
            .toList();
      });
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

  Future<void> _fetchFeeTypes() async {
    setState(() {
      _loadingFees = true;
      _feesError = null;
    });

    try {
      final res = await widget.apiClient.get('/fee-types');
      final raw = (res['data'] as List<dynamic>?) ?? const [];
      if (!mounted) return;
      setState(() {
        _feeTypes = raw
            .map((e) => FeeTypeItem.fromJson(e as Map<String, dynamic>))
            .where((f) => f.isActive)
            .toList();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _feesError = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _feesError = 'Không thể tải bảng biểu phí tòa nhà.');
      }
    } finally {
      if (mounted) setState(() => _loadingFees = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Điện nước & Biểu phí'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1E293B),
        elevation: 0,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: SegmentedTabBar(
              labels: const ['Chỉ số điện nước', 'Biểu phí dịch vụ'],
              selectedIndex: _tabIndex,
              onChanged: (idx) => setState(() => _tabIndex = idx),
            ),
          ),
          const Divider(height: 1, color: Color(0xFFCBD5E1)),
          Expanded(
            child: _tabIndex == 0 ? _buildReadingsTab() : _buildFeesTab(),
          ),
        ],
      ),
    );
  }

  Widget _buildReadingsTab() {
    if (widget.apartments.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Bạn chưa được gán căn hộ nào để xem chỉ số điện nước.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF64748B)),
          ),
        ),
      );
    }

    final filtered = _readings.where((r) {
      if (_utilityTypeFilter == 'ALL') return true;
      return r.utilityType == _utilityTypeFilter;
    }).toList();

    return RefreshIndicator(
      onRefresh: _fetchReadings,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.apartments.length > 1) ...[
            DropdownButtonFormField<String>(
              initialValue: _selectedApartmentId,
              decoration: const InputDecoration(
                labelText: 'Chọn căn hộ',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
              items: widget.apartments
                  .map(
                    (apt) => DropdownMenuItem(
                      value: apt.id,
                      child: Text('Căn ${apt.apartmentNumber}'),
                    ),
                  )
                  .toList(),
              onChanged: (val) {
                if (val != null && val != _selectedApartmentId) {
                  setState(() => _selectedApartmentId = val);
                  _fetchReadings();
                }
              },
            ),
            const SizedBox(height: 12),
          ],
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('Tất cả'),
                  selected: _utilityTypeFilter == 'ALL',
                  onSelected: (_) => setState(() => _utilityTypeFilter = 'ALL'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Điện'),
                  selected: _utilityTypeFilter == 'ELECTRICITY',
                  onSelected: (_) =>
                      setState(() => _utilityTypeFilter = 'ELECTRICITY'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Nước'),
                  selected: _utilityTypeFilter == 'WATER',
                  onSelected: (_) =>
                      setState(() => _utilityTypeFilter = 'WATER'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_loadingReadings)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_readingsError != null)
            _buildRetryBox(_readingsError!, _fetchReadings)
          else if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Text(
                'Chưa có dữ liệu chốt chỉ số điện nước cho căn hộ này.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF64748B)),
              ),
            )
          else
            ...filtered.map(_buildReadingCard),
        ],
      ),
    );
  }

  Widget _buildReadingCard(MeterReadingItem item) {
    final isElec = item.isElectricity;
    final estimated = item.resolvedEstimatedAmount;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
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
              CircleAvatar(
                radius: 16,
                backgroundColor: isElec
                    ? const Color(0xFFFEF3C7)
                    : const Color(0xFFDBEAFE),
                child: Icon(
                  isElec ? Icons.bolt_rounded : Icons.water_drop_outlined,
                  size: 18,
                  color: isElec
                      ? const Color(0xFFD97706)
                      : const Color(0xFF2563EB),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.utilityTypeLabel,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    Text(
                      item.formattedPeriod,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF263852),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${formatDecimalDisplay(item.usage)} ${item.unit}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 20, color: Color(0xFFE2E8F0)),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Chỉ số cũ: ${formatDecimalDisplay(item.previousIndex)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF475569),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Chỉ số mới: ${formatDecimalDisplay(item.currentIndex)}',
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1E293B),
                  ),
                ),
              ),
            ],
          ),
          if (estimated > 0) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Text(
                    'Thành tiền tạm tính:',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    formatVnd(estimated),
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF15803D),
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (item.readingDate != null && item.readingDate!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Ngày chốt: ${formatDateString(item.readingDate!)}',
              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFeesTab() {
    if (_loadingFees) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_feesError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _buildRetryBox(_feesError!, _fetchFeeTypes),
        ),
      );
    }
    if (_feeTypes.isEmpty) {
      return const Center(
        child: Text(
          'Chưa có dữ liệu biểu phí.',
          style: TextStyle(color: Color(0xFF64748B)),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchFeeTypes,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _feeTypes.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final fee = _feeTypes[index];
          final hasRate = fee.unit.trim().isNotEmpty;
          final priceInt = parseWholeMoney(fee.unitPrice);
          return Container(
            padding: const EdgeInsets.all(14),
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
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE2E8F0),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        fee.code,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF263852),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        fee.name,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  hasRate
                      ? 'Đơn giá: ${formatVnd(priceInt)} / ${fee.unit.trim()}'
                      : 'Chưa áp dụng đơn giá',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: hasRate
                        ? const Color(0xFF263852)
                        : const Color(0xFF64748B),
                  ),
                ),
                if (fee.description != null &&
                    fee.description!.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    fee.description!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildRetryBox(String message, VoidCallback onRetry) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFDC2626)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 13),
          ),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: onRetry, child: const Text('Thử lại')),
        ],
      ),
    );
  }
}
