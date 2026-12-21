import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../apartments/apartment_models.dart';
import 'utility_models.dart';

String _currentPeriod() {
  final now = DateTime.now();
  return '${now.year}-${now.month.toString().padLeft(2, '0')}';
}

String _nextMonthFirstDay() {
  final now = DateTime.now();
  final nextYear = now.month == 12 ? now.year + 1 : now.year;
  final nextMonth = now.month == 12 ? 1 : now.month + 1;
  return '$nextYear-${nextMonth.toString().padLeft(2, '0')}-01';
}

String describeFieldReason(String reason) {
  switch (reason) {
    case 'REQUIRED':
      return 'Trường này là bắt buộc.';
    case 'INVALID_FORMAT':
      return 'Định dạng không hợp lệ.';
    case 'INVALID_VALUE':
      return 'Giá trị không hợp lệ.';
    case 'FUTURE_PERIOD':
      return 'Không được nhập kỳ sau tháng hiện tại.';
    case 'REQUIRED_FOR_FIRST_READING':
      return 'Lần ghi đầu tiên bắt buộc nhập chỉ số cũ (previousReading).';
    case 'REQUIRED_WHEN_PREVIOUS_DIFFERS':
      return 'Chỉ số cũ khác kỳ trước (vd: thay đồng hồ) nên bắt buộc nhập ghi chú.';
    case 'BELOW_PREVIOUS_READING':
      return 'Chỉ số mới không được thấp hơn chỉ số cũ.';
    case 'ALREADY_RECORDED':
      return 'Kỳ này đã có chỉ số. Dùng nút Sửa trên bảng.';
    case 'LATER_PERIOD_RECORDED':
      return 'Đã có chỉ số của kỳ sau, không thể ghi kỳ cũ hơn.';
    case 'NEXT_PERIOD_LOCKED':
      return 'Kỳ kế tiếp đã phát hành hóa đơn nên không thể đổi chỉ số này.';
    case 'ABOVE_NEXT_READING':
      return 'Chỉ số mới không được vượt quá chỉ số của kỳ kế tiếp.';
    case 'NOT_FIRST_DAY_OF_MONTH':
      return 'Ngày bắt đầu áp dụng phải là ngày mùng 1 của tháng (YYYY-MM-01).';
    case 'REQUIRED_FOR_FIRST_RATE':
      return 'Cần nhập đơn vị tính khi tạo đơn giá đầu tiên.';
    case 'DIFFERENT_FROM_CURRENT_RATE':
      return 'Đơn vị tính phải khớp với đơn giá hiện tại.';
    case 'NOT_AFTER_CURRENT_RATE':
      return 'Ngày áp dụng phải sau ngày bắt đầu của đơn giá hiện tại.';
    case 'PERIOD_ALREADY_INVOICED':
      return 'Kỳ này đã có hóa đơn phát hành dùng loại phí này.';
    default:
      return reason;
  }
}

class RecordUtilityReadingModal extends StatefulWidget {
  final ApiClient apiClient;
  final String apartmentId;
  final String apartmentNumber;
  final List<ApartmentSummary> apartments;

  const RecordUtilityReadingModal({
    super.key,
    required this.apiClient,
    required this.apartmentId,
    required this.apartmentNumber,
    this.apartments = const [],
  });

  @override
  State<RecordUtilityReadingModal> createState() =>
      _RecordUtilityReadingModalState();
}

class _RecordUtilityReadingModalState extends State<RecordUtilityReadingModal> {
  final _formKey = GlobalKey<FormState>();
  late String _apartmentId = widget.apartmentId;
  String _utilityType = 'ELECTRICITY';
  final _periodCtrl = TextEditingController(text: _currentPeriod());
  final _prevCtrl = TextEditingController();
  final _currCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  bool _saving = false;
  String? _generalError;
  Map<String, String> _fieldErrors = const {};

  @override
  void dispose() {
    _periodCtrl.dispose();
    _prevCtrl.dispose();
    _currCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _generalError = null;
      _fieldErrors = const {};
    });
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);

    final prev = _prevCtrl.text.trim();
    final note = _noteCtrl.text.trim();
    final body = <String, dynamic>{
      'utilityType': _utilityType,
      'period': _periodCtrl.text.trim(),
      'currentReading': _currCtrl.text.trim(),
      if (prev.isNotEmpty) 'previousReading': prev,
      if (note.isNotEmpty) 'note': note,
    };

    try {
      await widget.apiClient.post(
        '/apartments/$_apartmentId/utility-readings',
        body: body,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      final map = <String, String>{};
      for (final f in e.fields) {
        map[f.field] = describeFieldReason(f.reason);
      }
      setState(() {
        _fieldErrors = map;
        _generalError = _mapGeneralError(e);
      });
    } catch (_) {
      if (mounted) {
        setState(() => _generalError = 'Không thể kết nối máy chủ.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _mapGeneralError(ApiException e) {
    if (e.code == 'READING_ALREADY_EXISTS') {
      return 'Kỳ này đã có chỉ số khác. Vui lòng dùng nút Sửa trên danh sách.';
    }
    if (e.code == 'LATER_READING_EXISTS') {
      return 'Đã có chỉ số ở kỳ sau nên không thể ghi kỳ cũ hơn.';
    }
    return e.message;
  }

  @override
  Widget build(BuildContext context) {
    final unit = _utilityType == 'ELECTRICITY' ? 'kWh' : 'm3';

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF94A3B8)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(26),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.apartments.length > 1
                      ? 'Ghi chỉ số Điện / Nước'
                      : 'Ghi chỉ số Điện / Nước — Căn ${widget.apartmentNumber}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Bỏ trống Chỉ số cũ để hệ thống tự nối từ chỉ số mới kỳ trước (bắt buộc nhập ở lần ghi đầu hoặc khi thay đồng hồ).',
                  style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 16),

                if (_generalError != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFDC2626)),
                    ),
                    child: Text(
                      _generalError!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFB91C1C),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                if (widget.apartments.length > 1) ...[
                  DropdownButtonFormField<String>(
                    initialValue: _apartmentId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Căn hộ *',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final apartment in widget.apartments)
                        DropdownMenuItem(
                          value: apartment.id,
                          child: Text(
                            'Căn ${apartment.apartmentNumber} (T${apartment.floorNumber})',
                          ),
                        ),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) {
                            if (value == null) return;
                            setState(() {
                              _apartmentId = value;
                              _generalError = null;
                              _fieldErrors = const {};
                            });
                          },
                  ),
                  const SizedBox(height: 14),
                ],

                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _utilityType,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Loại dịch vụ *',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'ELECTRICITY',
                            child: Text('Điện (kWh)'),
                          ),
                          DropdownMenuItem(
                            value: 'WATER',
                            child: Text('Nước (m3)'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _utilityType = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _periodCtrl,
                        decoration: InputDecoration(
                          labelText: 'Kỳ ghi (YYYY-MM) *',
                          errorText: _fieldErrors['period'],
                          border: const OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final val = v?.trim() ?? '';
                          if (!RegExp(r'^\d{4}-(0[1-9]|1[0-2])$')
                              .hasMatch(val)) {
                            return 'Định dạng YYYY-MM.';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _prevCtrl,
                        decoration: InputDecoration(
                          labelText: 'Chỉ số cũ ($unit)',
                          hintText: 'Tự động nếu đã có kỳ trước',
                          errorText: _fieldErrors['previousReading'],
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _currCtrl,
                        decoration: InputDecoration(
                          labelText: 'Chỉ số mới ($unit) *',
                          hintText: 'VD: 1610.5',
                          errorText: _fieldErrors['currentReading'],
                          border: const OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final val = v?.trim() ?? '';
                          if (val.isEmpty) return 'Nhập chỉ số mới.';
                          if (!RegExp(r'^\d{1,15}(\.\d{1,3})?$')
                              .hasMatch(val)) {
                            return 'Số không âm, tối đa 3 số lẻ.';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                TextFormField(
                  controller: _noteCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'Ghi chú',
                    hintText: 'Bắt buộc nếu nhập chỉ số cũ khác kỳ trước (thay đồng hồ)',
                    errorText: _fieldErrors['note'],
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 20),

                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(false),
                      child: const Text('Hủy'),
                    ),
                    const SizedBox(width: 12),
                    FilledButton(
                      onPressed: _saving ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF263852),
                      ),
                      child: Text(_saving ? 'Đang lưu...' : 'Lưu chỉ số'),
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

class EditUtilityReadingModal extends StatefulWidget {
  final ApiClient apiClient;
  final String apartmentId;
  final String apartmentNumber;
  final UtilityReading reading;

  const EditUtilityReadingModal({
    super.key,
    required this.apiClient,
    required this.apartmentId,
    required this.apartmentNumber,
    required this.reading,
  });

  @override
  State<EditUtilityReadingModal> createState() =>
      _EditUtilityReadingModalState();
}

class _EditUtilityReadingModalState extends State<EditUtilityReadingModal> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _prevCtrl;
  late final TextEditingController _currCtrl;
  late final TextEditingController _noteCtrl;

  bool _saving = false;
  String? _generalError;
  Map<String, String> _fieldErrors = const {};

  @override
  void initState() {
    super.initState();
    _prevCtrl = TextEditingController(text: widget.reading.previousReading);
    _currCtrl = TextEditingController(text: widget.reading.currentReading);
    _noteCtrl = TextEditingController(text: widget.reading.note ?? '');
  }

  @override
  void dispose() {
    _prevCtrl.dispose();
    _currCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _generalError = null;
      _fieldErrors = const {};
    });
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);

    final note = _noteCtrl.text.trim();
    final body = <String, dynamic>{
      'previousReading': _prevCtrl.text.trim(),
      'currentReading': _currCtrl.text.trim(),
      'note': note.isEmpty ? null : note,
    };

    try {
      await widget.apiClient.patch(
        '/apartments/${widget.apartmentId}/utility-readings/${widget.reading.id}',
        body: body,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      final map = <String, String>{};
      for (final f in e.fields) {
        map[f.field] = describeFieldReason(f.reason);
      }
      setState(() {
        _fieldErrors = map;
        _generalError = e.code == 'READING_LOCKED'
            ? 'Chỉ số đã vào hóa đơn phát hành, không thể sửa.'
            : e.code == 'NEXT_READING_LOCKED'
            ? 'Kỳ kế tiếp đã phát hành hóa đơn, không thể sửa chỉ số mới.'
            : e.code == 'ABOVE_NEXT_READING'
            ? 'Chỉ số mới không được vượt quá chỉ số của kỳ kế tiếp.'
            : e.message;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _generalError = 'Không thể kết nối máy chủ.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.reading;
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF94A3B8)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(26),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Sửa chỉ số ${r.utilityType == 'ELECTRICITY' ? 'Điện' : 'Nước'} — Căn ${widget.apartmentNumber} · Kỳ ${r.period}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 14),
                if (_generalError != null) ...[
                  Text(
                    _generalError!,
                    style: const TextStyle(
                      color: Color(0xFFB91C1C),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _prevCtrl,
                        decoration: InputDecoration(
                          labelText: 'Chỉ số cũ (${r.unit}) *',
                          errorText: _fieldErrors['previousReading'],
                          border: const OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final val = v?.trim() ?? '';
                          if (!RegExp(r'^\d{1,15}(\.\d{1,3})?$')
                              .hasMatch(val)) {
                            return 'Số không âm, tối đa 3 số lẻ.';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _currCtrl,
                        decoration: InputDecoration(
                          labelText: 'Chỉ số mới (${r.unit}) *',
                          errorText: _fieldErrors['currentReading'],
                          border: const OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final val = v?.trim() ?? '';
                          if (!RegExp(r'^\d{1,15}(\.\d{1,3})?$')
                              .hasMatch(val)) {
                            return 'Số không âm, tối đa 3 số lẻ.';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _noteCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'Ghi chú',
                    errorText: _fieldErrors['note'],
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(false),
                      child: const Text('Hủy'),
                    ),
                    const SizedBox(width: 12),
                    FilledButton(
                      onPressed: _saving ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF263852),
                      ),
                      child: Text(_saving ? 'Đang lưu...' : 'Lưu thay đổi'),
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

class CreateFeeRateModal extends StatefulWidget {
  final ApiClient apiClient;
  final FeeType feeType;

  const CreateFeeRateModal({
    super.key,
    required this.apiClient,
    required this.feeType,
  });

  @override
  State<CreateFeeRateModal> createState() => _CreateFeeRateModalState();
}

class _CreateFeeRateModalState extends State<CreateFeeRateModal> {
  final _formKey = GlobalKey<FormState>();
  final _unitPriceCtrl = TextEditingController();
  final _effectiveFromCtrl = TextEditingController(text: _nextMonthFirstDay());
  late final TextEditingController _unitCtrl;

  bool _saving = false;
  String? _generalError;
  Map<String, String> _fieldErrors = const {};

  bool get _needsInitialUnit => widget.feeType.rates.isEmpty;

  @override
  void initState() {
    super.initState();
    _unitCtrl = TextEditingController(
      text: widget.feeType.currentRate?.unit ?? '',
    );
  }

  @override
  void dispose() {
    _unitPriceCtrl.dispose();
    _effectiveFromCtrl.dispose();
    _unitCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _generalError = null;
      _fieldErrors = const {};
    });
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);

    final body = <String, dynamic>{
      'unitPrice': _unitPriceCtrl.text.trim(),
      'effectiveFrom': _effectiveFromCtrl.text.trim(),
      if (_needsInitialUnit) 'unit': _unitCtrl.text.trim(),
    };

    try {
      await widget.apiClient.post(
        '/fee-types/${widget.feeType.id}/rates',
        body: body,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      final map = <String, String>{};
      for (final f in e.fields) {
        map[f.field] = describeFieldReason(f.reason);
      }
      setState(() {
        _fieldErrors = map;
        _generalError = e.code == 'RATE_PERIOD_CONFLICT'
            ? 'Ngày áp dụng phải sau ngày bắt đầu của đơn giá hiện tại.'
            : e.code == 'RATE_PERIOD_INVOICED'
            ? 'Đã có hóa đơn phát hành dùng loại phí này từ kỳ đó.'
            : e.message;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _generalError = 'Không thể kết nối máy chủ.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ft = widget.feeType;
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF94A3B8)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(26),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Cập nhật đơn giá — ${ft.name} (${ft.code})',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  ft.currentRate != null
                      ? 'Đơn giá hiện hành: ${ft.currentRate!.unitPrice} đ/${ft.currentRate!.unit} (từ ${ft.currentRate!.effectiveFrom})'
                      : 'Chưa có đơn giá — nhập đơn vị tính và đơn giá đầu tiên.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 16),

                if (_generalError != null) ...[
                  Text(
                    _generalError!,
                    style: const TextStyle(
                      color: Color(0xFFB91C1C),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                TextFormField(
                  controller: _unitPriceCtrl,
                  decoration: InputDecoration(
                    labelText: 'Đơn giá mới (VNĐ) *',
                    hintText: 'VD: 3800',
                    errorText: _fieldErrors['unitPrice'],
                    border: const OutlineInputBorder(),
                  ),
                  validator: (v) {
                    final val = v?.trim() ?? '';
                    if (!RegExp(r'^\d+(\.\d{1,4})?$').hasMatch(val)) {
                      return 'Số không âm, tối đa 4 chữ số thập phân.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),

                TextFormField(
                  controller: _effectiveFromCtrl,
                  decoration: InputDecoration(
                    labelText: 'Áp dụng từ ngày (YYYY-MM-01) *',
                    helperText: 'Phải là ngày mùng 1 của tháng.',
                    errorText: _fieldErrors['effectiveFrom'],
                    border: const OutlineInputBorder(),
                  ),
                  validator: (v) {
                    final val = v?.trim() ?? '';
                    if (!RegExp(r'^\d{4}-(0[1-9]|1[0-2])-01$').hasMatch(val)) {
                      return 'Phải có dạng YYYY-MM-01.';
                    }
                    return null;
                  },
                ),

                if (_needsInitialUnit) ...[
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _unitCtrl,
                    decoration: InputDecoration(
                      labelText: 'Đơn vị tính *',
                      hintText: 'VD: kWh, m3, m2',
                      errorText: _fieldErrors['unit'],
                      border: const OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Nhập đơn vị.' : null,
                  ),
                ],
                const SizedBox(height: 18),

                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(false),
                      child: const Text('Hủy'),
                    ),
                    const SizedBox(width: 12),
                    FilledButton(
                      onPressed: _saving ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF263852),
                      ),
                      child: Text(_saving ? 'Đang lưu...' : 'Lưu đơn giá'),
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
