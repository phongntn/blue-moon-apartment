import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import 'apartment_models.dart';

String _todayIsoDate() {
  final now = DateTime.now();
  final y = now.year.toString().padLeft(4, '0');
  final m = now.month.toString().padLeft(2, '0');
  final d = now.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

bool _isValidIsoDate(String val) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(val)) return false;
  return DateTime.tryParse(val) != null;
}

class CreateResidencyModal extends StatefulWidget {
  final ApiClient apiClient;
  final String apartmentId;
  final String apartmentNumber;

  const CreateResidencyModal({
    super.key,
    required this.apiClient,
    required this.apartmentId,
    required this.apartmentNumber,
  });

  @override
  State<CreateResidencyModal> createState() => _CreateResidencyModalState();
}

class _CreateResidencyModalState extends State<CreateResidencyModal> {
  final _formKey = GlobalKey<FormState>();
  bool _useExistingResident = false;
  final _searchCtrl = TextEditingController();
  final _fullNameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _moveInDateCtrl = TextEditingController(text: _todayIsoDate());
  String _residencyType = 'PERMANENT';

  bool _saving = false;
  bool _searching = false;
  List<Resident> _availableResidents = const [];
  Resident? _selectedResident;
  String? _searchError;
  String? _error;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _fullNameCtrl.dispose();
    _phoneCtrl.dispose();
    _moveInDateCtrl.dispose();
    super.dispose();
  }

  Future<void> _searchResidents() async {
    if (_searching || _saving) return;
    setState(() {
      _searching = true;
      _searchError = null;
    });
    final query = Uri(queryParameters: {'q': _searchCtrl.text.trim()}).query;
    try {
      final response = await widget.apiClient.get(
        '/apartments/${widget.apartmentId}/available-residents?$query',
      );
      final data = response['data'] as List<dynamic>;
      if (!mounted) return;
      setState(() {
        _availableResidents = data
            .map((item) => Resident.fromJson(item as Map<String, dynamic>))
            .toList();
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _availableResidents = const [];
          _searchError = 'Không thể tải danh sách cư dân. Vui lòng thử lại.';
        });
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Widget _buildResidentSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                enabled: !_saving && !_searching,
                onSubmitted: (_) => _searchResidents(),
                decoration: const InputDecoration(
                  labelText: 'Tìm theo họ và tên',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: _searching || _saving ? null : _searchResidents,
              child: const Text('Tìm'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Cư dân hiện không cư trú tại chung cư',
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
        const SizedBox(height: 4),
        if (_searching)
          const Center(child: CircularProgressIndicator())
        else if (_searchError != null)
          Text(_searchError!, style: const TextStyle(color: Color(0xFFB91C1C)))
        else if (_availableResidents.isEmpty)
          const Text('Không tìm thấy cư dân phù hợp.')
        else
          SizedBox(
            height: 160,
            child: ListView.builder(
              itemCount: _availableResidents.length,
              itemBuilder: (context, index) {
                final resident = _availableResidents[index];
                final selected = _selectedResident?.id == resident.id;
                return ListTile(
                  dense: true,
                  selected: selected,
                  title: Text(resident.fullName),
                  subtitle: Text(
                    resident.phoneNumber ?? 'Chưa có số điện thoại',
                  ),
                  trailing: Icon(
                    selected
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                  ),
                  onTap: _saving
                      ? null
                      : () => setState(() {
                          _selectedResident = resident;
                          _error = null;
                        }),
                );
              },
            ),
          ),
        if (_selectedResident != null)
          Text(
            'Đã chọn: ${_selectedResident!.fullName}'
            '${_selectedResident!.phoneNumber == null ? '' : ' · ${_selectedResident!.phoneNumber}'}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
      ],
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_useExistingResident && _selectedResident == null) {
      setState(() => _error = 'Vui lòng chọn cư dân từ danh sách.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });

    final body = <String, dynamic>{
      'moveInDate': _moveInDateCtrl.text.trim(),
      'residencyType': _residencyType,
    };
    if (_useExistingResident) {
      body['residentId'] = _selectedResident!.id;
    } else {
      final phone = _phoneCtrl.text.trim();
      body['resident'] = <String, dynamic>{
        'fullName': _fullNameCtrl.text.trim(),
        if (phone.isNotEmpty) 'phoneNumber': phone,
      };
    }

    try {
      await widget.apiClient.post(
        '/apartments/${widget.apartmentId}/residencies',
        body: body,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = _mapError(e));
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không thể kết nối máy chủ.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _mapError(ApiException e) {
    switch (e.code) {
      case 'RESIDENT_NOT_FOUND':
        return 'Không tìm thấy hồ sơ cư dân đã chọn. Vui lòng tìm lại.';
      case 'RESIDENCY_PERIOD_CONFLICT':
        return 'Cư dân đã có lượt cư trú trùng với thời gian vào ở đã chọn.';
      case 'INVALID_INPUT':
        return 'Vui lòng kiểm tra thông tin và ngày vào ở. Ngày vào ở không được sau hôm nay.';
      default:
        return 'Không thể ghi nhận vào ở. Vui lòng thử lại.';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF94A3B8)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(26),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Ghi nhận vào ở — Căn hộ ${widget.apartmentNumber}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 14),

                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Cư dân mới')),
                    ButtonSegment(value: true, label: Text('Đã có hồ sơ')),
                  ],
                  selected: {_useExistingResident},
                  onSelectionChanged: _saving
                      ? null
                      : (v) {
                          setState(() {
                            _useExistingResident = v.first;
                            _error = null;
                          });
                          if (_useExistingResident) _searchResidents();
                        },
                ),
                const SizedBox(height: 16),

                if (_error != null) ...[
                  Text(
                    _error!,
                    style: const TextStyle(
                      color: Color(0xFFB91C1C),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                if (_useExistingResident)
                  _buildResidentSelector()
                else ...[
                  TextFormField(
                    controller: _fullNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Họ và tên cư dân *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) {
                      final val = v?.trim() ?? '';
                      if (val.isEmpty || val.length > 150) {
                        return 'Nhập họ tên (1–150 ký tự).';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _phoneCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Số điện thoại',
                      hintText: 'Không bắt buộc',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) {
                      final val = v?.trim() ?? '';
                      if (val.length > 30) return 'Tối đa 30 ký tự.';
                      return null;
                    },
                  ),
                ],
                const SizedBox(height: 14),

                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _moveInDateCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Ngày vào ở *',
                          hintText: 'Ví dụ: 2026-01-15',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) => _isValidIsoDate(v?.trim() ?? '')
                            ? null
                            : 'Nhập ngày theo thứ tự năm-tháng-ngày.',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _residencyType,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Loại cư trú *',
                          border: OutlineInputBorder(),
                        ),
                        items: residencyTypes
                            .map(
                              (t) => DropdownMenuItem(
                                value: t,
                                child: Text(formatResidencyType(t)),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _residencyType = v);
                        },
                      ),
                    ),
                  ],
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
                      child: Text(_saving ? 'Đang lưu...' : 'Ghi nhận vào ở'),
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

class EditResidentModal extends StatefulWidget {
  final ApiClient apiClient;
  final String apartmentId;
  final ResidencyItem residency;

  const EditResidentModal({
    super.key,
    required this.apiClient,
    required this.apartmentId,
    required this.residency,
  });

  @override
  State<EditResidentModal> createState() => _EditResidentModalState();
}

class _EditResidentModalState extends State<EditResidentModal> {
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

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    final trimmedPhone = _phoneCtrl.text.trim();
    try {
      await widget.apiClient.patch(
        '/apartments/${widget.apartmentId}/residents/${widget.residency.resident!.id}',
        body: {
          'fullName': _nameCtrl.text.trim(),
          'phoneNumber': trimmedPhone.isEmpty ? null : trimmedPhone,
          if (_residencyType != widget.residency.residencyType)
            'residencyType': _residencyType,
        },
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(
          () => _error = e.statusCode == 404
              ? 'Cư dân không còn cư trú tại căn hộ này.'
              : 'Không thể lưu thay đổi. Vui lòng kiểm tra thông tin.',
        );
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể lưu thay đổi.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF94A3B8)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(26),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Cập nhật thông tin cư dân',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 14),
                if (_error != null) ...[
                  Text(
                    _error!,
                    style: const TextStyle(
                      color: Color(0xFFB91C1C),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Họ và tên *',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    final val = v?.trim() ?? '';
                    if (val.isEmpty || val.length > 150) {
                      return 'Nhập họ tên (1–150 ký tự).';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _phoneCtrl,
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
                          if (value != null) {
                            setState(() => _residencyType = value);
                          }
                        },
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

class MoveOutModal extends StatefulWidget {
  final ApiClient apiClient;
  final String apartmentId;
  final ResidencyItem residency;

  const MoveOutModal({
    super.key,
    required this.apiClient,
    required this.apartmentId,
    required this.residency,
  });

  @override
  State<MoveOutModal> createState() => _MoveOutModalState();
}

class _MoveOutModalState extends State<MoveOutModal> {
  final _formKey = GlobalKey<FormState>();
  final _moveOutDateCtrl = TextEditingController(text: _todayIsoDate());
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _moveOutDateCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await widget.apiClient.patch(
        '/apartments/${widget.apartmentId}/residencies/${widget.residency.id}/move-out',
        body: {'moveOutDate': _moveOutDateCtrl.text.trim()},
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          if (e.code == 'RESIDENCY_ALREADY_ENDED') {
            _error = 'Lượt cư trú này đã ghi nhận ngày ra ở trước đó.';
          } else if (e.code == 'RESIDENCY_PERIOD_CONFLICT') {
            _error = 'Ngày ra ở xung đột với khoảng ngày cư trú khác.';
          } else {
            _error = 'Không thể ghi nhận ra ở. Vui lòng kiểm tra ngày đã nhập.';
          }
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể kết nối máy chủ.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.residency.resident?.fullName ?? 'Cư dân';
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF94A3B8)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(26),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Ghi nhận ra ở — $name',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Ngày vào ở hiện tại: ${widget.residency.moveInDate}. Lượt cư trú sẽ được chuyển vào lịch sử.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 16),
                if (_error != null) ...[
                  Text(
                    _error!,
                    style: const TextStyle(
                      color: Color(0xFFB91C1C),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                TextFormField(
                  controller: _moveOutDateCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Ngày ra ở *',
                    hintText: 'Ví dụ: 2026-01-15',
                    helperText:
                        'Phải sau ngày vào ở và không sau ngày hôm nay.',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    final val = v?.trim() ?? '';
                    if (!_isValidIsoDate(val)) {
                      return 'Nhập ngày theo thứ tự năm-tháng-ngày.';
                    }
                    final outDate = DateTime.parse(val);
                    final inDate = DateTime.tryParse(
                      widget.residency.moveInDate,
                    );
                    if (inDate != null && !outDate.isAfter(inDate)) {
                      return 'Ngày ra ở phải sau ngày vào ở (${widget.residency.moveInDate}).';
                    }
                    return null;
                  },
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
                        backgroundColor: const Color(0xFFDC2626),
                      ),
                      child: Text(_saving ? 'Đang lưu...' : 'Xác nhận ra ở'),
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
