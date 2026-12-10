import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import '../apartments/apartment_models.dart';
import 'create_parking_registration_screen.dart';
import 'parking_models.dart';
import 'parking_service.dart';

class ParkingScreen extends StatefulWidget {
  final ApiClient apiClient;
  final List<ApartmentSummary> apartments;

  const ParkingScreen({
    super.key,
    required this.apiClient,
    required this.apartments,
  });

  @override
  State<ParkingScreen> createState() => _ParkingScreenState();
}

class _ParkingScreenState extends State<ParkingScreen> {
  late final ParkingService _parkingService;

  int _subTab = 0; // 0 = Vé & Đăng ký của tôi, 1 = Chỗ trống bãi đỗ
  bool _isLoading = true;
  String? _errorMessage;

  List<ParkingRegistration> _registrations = const [];
  List<ParkingArea> _areas = const [];

  @override
  void initState() {
    super.initState();
    _parkingService = ParkingService(widget.apiClient);
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        _parkingService.getRegistrations(),
        _parkingService.getParkingAreas(),
      ]);
      if (!mounted) return;
      setState(() {
        _registrations = results[0] as List<ParkingRegistration>;
        _areas = results[1] as List<ParkingArea>;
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
        _errorMessage = 'Không thể tải dữ liệu gửi xe. Vui lòng thử lại.';
        _isLoading = false;
      });
    }
  }

  Future<void> _openCreateRegistration() async {
    final created = await Navigator.of(context).push<ParkingRegistration>(
      MaterialPageRoute(
        builder: (_) => CreateParkingRegistrationScreen(
          apiClient: widget.apiClient,
          apartments: widget.apartments,
        ),
      ),
    );
    if (created != null) {
      _loadData();
    }
  }

  String _formatDate(DateTime dt) {
    final local = dt.toLocal();
    final d = local.day.toString().padLeft(2, '0');
    final m = local.month.toString().padLeft(2, '0');
    return '$d/$m/${local.year}';
  }

  (Color, Color) _regBadgeStyle(String status) {
    switch (status) {
      case 'PENDING':
        return (const Color(0xFFB45309), const Color(0xFFFEF3C7));
      case 'APPROVED':
        return (const Color(0xFF15803D), const Color(0xFFDCFCE7));
      case 'REJECTED':
        return (const Color(0xFFB91C1C), const Color(0xFFFEE2E2));
      default:
        return (const Color(0xFF475569), const Color(0xFFF1F5F9));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Gửi xe & Bãi đỗ'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1E293B),
        elevation: 0,
      ),
      floatingActionButton: _subTab == 0
          ? FloatingActionButton.extended(
              onPressed: _openCreateRegistration,
              backgroundColor: const Color(0xFF263852),
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Đăng ký vé tháng'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _SegmentButton(
                      label: 'Đăng ký & Vé tháng (${_registrations.length})',
                      active: _subTab == 0,
                      onTap: () => setState(() => _subTab = 0),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _SegmentButton(
                      label: 'Chỗ trống bãi đỗ (${_areas.length})',
                      active: _subTab == 1,
                      onTap: () => setState(() => _subTab = 1),
                    ),
                  ),
                ],
              ),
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
                            onPressed: _loadData,
                            child: const Text('Thử lại'),
                          ),
                        ],
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _loadData,
                    child: _subTab == 0
                        ? _buildRegistrationsList()
                        : _buildAreasList(),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildRegistrationsList() {
    if (_registrations.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(32),
        children: const [
          SizedBox(height: 48),
          Icon(
            Icons.directions_car_outlined,
            size: 48,
            color: Color(0xFF64748B),
          ),
          SizedBox(height: 12),
          Text(
            'Chưa có đăng ký gửi xe tháng nào.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1E293B),
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Nhấn "Đăng ký vé tháng" bên dưới để đăng ký thẻ gửi xe cho căn hộ của bạn.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
          ),
        ],
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
      itemCount: _registrations.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final reg = _registrations[index];
        final badge = _regBadgeStyle(reg.status);
        final v = reg.vehicle;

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
                  Icon(
                    v.vehicleType == 'CAR'
                        ? Icons.directions_car_filled_rounded
                        : Icons.two_wheeler_rounded,
                    color: const Color(0xFF263852),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    v.licensePlate,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '· Căn ${reg.apartmentNumber}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF263852),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: badge.$2,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      reg.statusLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: badge.$1,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '${v.vehicleTypeLabel}'
                '${v.brand != null && v.brand!.isNotEmpty ? ' · ${v.brand}' : ''}'
                '${v.color != null && v.color!.isNotEmpty ? ' · Màu ${v.color}' : ''}',
                style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
              ),
              const SizedBox(height: 4),
              Text(
                'Bắt đầu dự kiến: ${reg.requestedStartDate} · Gửi ngày ${_formatDate(reg.submittedAt)}',
                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
              if (reg.reviewNote != null &&
                  reg.reviewNote!.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    'Ghi chú BQL: ${reg.reviewNote}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF334155),
                    ),
                  ),
                ),
              ],
              if (reg.monthlyPasses.isNotEmpty) ...[
                const SizedBox(height: 10),
                const Divider(height: 1, color: Color(0xFFCBD5E1)),
                const SizedBox(height: 8),
                const Text(
                  'Vé tháng đã cấp:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 6),
                ...reg.monthlyPasses.map(
                  (pass) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.confirmation_number_outlined,
                          size: 15,
                          color: Color(0xFF15803D),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${pass.passNumber} (${pass.validFrom} → ${pass.validUntil})',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                        ),
                        Text(
                          pass.statusLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: pass.status == 'ACTIVE'
                                ? const Color(0xFF15803D)
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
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

  Widget _buildAreasList() {
    if (_areas.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(32),
        children: const [
          SizedBox(height: 48),
          Text(
            'Chưa có thông tin khu đỗ xe.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF64748B)),
          ),
        ],
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _areas.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final area = _areas[index];
        final ratio = area.capacity > 0
            ? (area.occupied / area.capacity).clamp(0.0, 1.0)
            : 0.0;
        final isActive = area.status == 'ACTIVE';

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
                      color: const Color(0xFF263852),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      area.code,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      area.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                  ),
                  Text(
                    area.statusLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isActive
                          ? const Color(0xFF15803D)
                          : const Color(0xFFB45309),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Tầng ${area.floor} · ${area.vehicleTypeLabel}',
                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 7,
                  backgroundColor: const Color(0xFFE2E8F0),
                  color: area.available > 0
                      ? const Color(0xFF263852)
                      : const Color(0xFFDC2626),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Đang đỗ: ${area.occupied}/${area.capacity} chỗ',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF475569),
                    ),
                  ),
                  Text(
                    'Còn trống: ${area.available} chỗ',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: area.available > 0
                          ? const Color(0xFF15803D)
                          : const Color(0xFFDC2626),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SegmentButton extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _SegmentButton({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            color: active ? const Color(0xFF1E293B) : const Color(0xFF64748B),
          ),
        ),
      ),
    );
  }
}
