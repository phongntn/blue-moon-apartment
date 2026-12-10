import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import '../apartments/apartment_models.dart';
import 'parking_service.dart';

class CreateParkingRegistrationScreen extends StatefulWidget {
  final ApiClient apiClient;
  final List<ApartmentSummary> apartments;

  const CreateParkingRegistrationScreen({
    super.key,
    required this.apiClient,
    required this.apartments,
  });

  @override
  State<CreateParkingRegistrationScreen> createState() =>
      _CreateParkingRegistrationScreenState();
}

class _CreateParkingRegistrationScreenState
    extends State<CreateParkingRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _plateController = TextEditingController();
  final _brandController = TextEditingController();
  final _colorController = TextEditingController();
  late final ParkingService _parkingService;

  String? _selectedApartmentId;
  String _vehicleType = 'MOTORBIKE';
  DateTime _startDate = DateTime.now();

  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _parkingService = ParkingService(widget.apiClient);
    if (widget.apartments.isNotEmpty) {
      _selectedApartmentId = widget.apartments.first.id;
    }
  }

  @override
  void dispose() {
    _plateController.dispose();
    _brandController.dispose();
    _colorController.dispose();
    super.dispose();
  }

  String _formatIsoDate(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  String _formatDisplayDate(DateTime d) {
    final day = d.day.toString().padLeft(2, '0');
    final m = d.month.toString().padLeft(2, '0');
    return '$day/$m/${d.year}';
  }

  Future<void> _pickStartDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate.isBefore(today) ? today : _startDate,
      firstDate: today,
      lastDate: DateTime(today.year + 1, today.month, today.day),
    );
    if (picked != null && mounted) {
      setState(() => _startDate = picked);
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_selectedApartmentId == null) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final created = await _parkingService.createRegistration(
        apartmentId: _selectedApartmentId!,
        licensePlate: _plateController.text,
        vehicleType: _vehicleType,
        requestedStartDate: _formatIsoDate(_startDate),
        brand: _brandController.text,
        color: _colorController.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã gửi đơn đăng ký xe ${created.vehicle.licensePlate}.',
          ),
          backgroundColor: const Color(0xFF15803D),
        ),
      );
      Navigator.of(context).pop(created);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = _mapErrorMessage(e);
        _isSubmitting = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Lỗi kết nối tới máy chủ. Vui lòng thử lại.';
        _isSubmitting = false;
      });
    }
  }

  String _mapErrorMessage(ApiException e) {
    switch (e.code) {
      case 'APARTMENT_NOT_OWNED':
        return 'Bạn không sở hữu căn hộ đã chọn.';
      case 'REGISTRATION_EXISTS':
        return 'Biển số xe này đã có đơn đăng ký đang chờ duyệt hoặc đã được duyệt.';
      case 'VEHICLE_TYPE_MISMATCH':
        return 'Biển số này đã được đăng ký với loại phương tiện khác trong hệ thống.';
      case 'INVALID_INPUT':
        return 'Biển số (5–12 ký tự chữ/số) hoặc ngày bắt đầu chưa hợp lệ.';
      default:
        return e.message;
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasApartments = widget.apartments.isNotEmpty;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Đăng ký gửi xe tháng'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1E293B),
        elevation: 0,
      ),
      body: SafeArea(
        child: !hasApartments
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Bạn cần sở hữu ít nhất một căn hộ để đăng ký gửi xe tháng.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF64748B)),
                  ),
                ),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_errorMessage != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFFCA5A5)),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.error_outline,
                                color: Color(0xFFDC2626),
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _errorMessage!,
                                  style: const TextStyle(
                                    color: Color(0xFFB91C1C),
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      DropdownButtonFormField<String>(
                        initialValue: _selectedApartmentId,
                        decoration: const InputDecoration(
                          labelText: 'Căn hộ đăng ký *',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.apartment_rounded),
                        ),
                        items: widget.apartments
                            .map(
                              (apt) => DropdownMenuItem(
                                value: apt.id,
                                child: Text(
                                  'Căn ${apt.apartmentNumber} · Tầng ${apt.floorNumber}',
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: _isSubmitting
                            ? null
                            : (val) =>
                                  setState(() => _selectedApartmentId = val),
                        validator: (val) => (val == null || val.isEmpty)
                            ? 'Vui lòng chọn căn hộ.'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        initialValue: _vehicleType,
                        decoration: const InputDecoration(
                          labelText: 'Loại phương tiện *',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.directions_car_outlined),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'MOTORBIKE',
                            child: Text('Xe máy (MOTORBIKE)'),
                          ),
                          DropdownMenuItem(
                            value: 'CAR',
                            child: Text('Ô tô (CAR)'),
                          ),
                        ],
                        onChanged: _isSubmitting
                            ? null
                            : (val) {
                                if (val != null) {
                                  setState(() => _vehicleType = val);
                                }
                              },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _plateController,
                        enabled: !_isSubmitting,
                        textCapitalization: TextCapitalization.characters,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Biển số xe *',
                          hintText: 'Ví dụ: 30A-123.45 hoặc 29B19999',
                          helperText:
                              'Hệ thống tự chuẩn hóa viết hoa và bỏ dấu gạch/chấm (5–12 ký tự).',
                          border: OutlineInputBorder(),
                        ),
                        validator: (val) {
                          final normalized = (val ?? '')
                              .replaceAll(RegExp(r'[\s\.\-]'), '')
                              .toUpperCase();
                          if (normalized.isEmpty) {
                            return 'Vui lòng nhập biển số xe.';
                          }
                          if (normalized.length < 5 || normalized.length > 12) {
                            return 'Biển số sau chuẩn hóa phải dài 5–12 ký tự.';
                          }
                          if (!RegExp(r'^[A-Z0-9]+$').hasMatch(normalized)) {
                            return 'Biển số chỉ được chứa chữ cái và số.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      InkWell(
                        onTap: _isSubmitting ? null : _pickStartDate,
                        borderRadius: BorderRadius.circular(4),
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Ngày bắt đầu mong muốn *',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.calendar_today_outlined),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _formatDisplayDate(_startDate),
                                style: const TextStyle(fontSize: 15),
                              ),
                              const Text(
                                'Chọn ngày',
                                style: TextStyle(
                                  color: Color(0xFF263852),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _brandController,
                        enabled: !_isSubmitting,
                        maxLength: 100,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Hãng xe / Dòng xe (tùy chọn)',
                          hintText: 'Ví dụ: Honda Vision, Toyota Vios...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _colorController,
                        enabled: !_isSubmitting,
                        maxLength: 50,
                        decoration: const InputDecoration(
                          labelText: 'Màu sắc (tùy chọn)',
                          hintText: 'Ví dụ: Trắng, Đen, Xám...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF263852),
                          ),
                          onPressed: _isSubmitting ? null : _submit,
                          icon: _isSubmitting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(
                                  Icons.check_circle_outline,
                                  size: 18,
                                ),
                          label: Text(
                            _isSubmitting
                                ? 'Đang gửi đơn...'
                                : 'Gửi đăng ký vé tháng',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
