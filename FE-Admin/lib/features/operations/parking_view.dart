import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import 'basement_plan.dart';
import 'operations_models.dart';

const _vietnamOffset = Duration(hours: 7);

String _vietnamTimeLabel(String value) {
  final timestamp = DateTime.tryParse(value);
  if (timestamp == null) return value;
  final date = timestamp.toUtc().add(_vietnamOffset);
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  return '${twoDigits(date.day)}/${twoDigits(date.month)}/${date.year} '
      '${twoDigits(date.hour)}:${twoDigits(date.minute)}';
}

class ParkingView extends StatefulWidget {
  final ApiClient apiClient;
  const ParkingView({super.key, required this.apiClient});

  @override
  State<ParkingView> createState() => _ParkingViewState();
}

enum _ParkingTab {
  registrations('Đăng ký xe tháng'),
  sessions('Khu đỗ & Lượt xe'),
  map('Bản đồ hầm xe');

  const _ParkingTab(this.label);
  final String label;
}

class _ParkingViewState extends State<ParkingView> {
  _ParkingTab _subTab = _ParkingTab.registrations;
  String _selectedBasement = 'B1';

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
                    'Quản lý Gửi xe & Bãi đỗ',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Quản lý vé tháng, lượt xe ra vào và vị trí đỗ ô tô.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final tab in _ParkingTab.values)
                    ChoiceChip(
                      label: Text(tab.label),
                      selected: _subTab == tab,
                      onSelected: (_) => setState(() => _subTab = tab),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: switch (_subTab) {
              _ParkingTab.registrations =>
                _RegistrationsSubTab(apiClient: widget.apiClient),
              _ParkingTab.sessions =>
                _AreasAndSessionsSubTab(apiClient: widget.apiClient),
              _ParkingTab.map => BasementPlan(
                apiClient: widget.apiClient,
                floor: _selectedBasement,
                onFloorChanged: (floor) =>
                    setState(() => _selectedBasement = floor),
              ),
            },
          ),
        ],
      ),
    );
  }
}

class _RegistrationsSubTab extends StatefulWidget {
  final ApiClient apiClient;
  const _RegistrationsSubTab({required this.apiClient});

  @override
  State<_RegistrationsSubTab> createState() => _RegistrationsSubTabState();
}

class _RegistrationsSubTabState extends State<_RegistrationsSubTab> {
  bool _loading = true;
  String? _error;
  String? _filterStatus;
  List<ParkingRegistration> _items = const [];

  @override
  void initState() {
    super.initState();
    _fetchRegistrations();
  }

  Future<void> _fetchRegistrations() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final query = _filterStatus == null ? '' : '?status=$_filterStatus';
    try {
      final res = await widget.apiClient.get('/parking-registrations$query');
      final raw = (res['data'] as List<dynamic>?) ?? const [];
      if (!mounted) return;
      setState(() {
        _items = raw
            .map((e) => ParkingRegistration.fromJson(e as Map<String, dynamic>))
            .toList();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không thể tải danh sách đăng ký gửi xe.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openReviewDialog(
    ParkingRegistration reg,
    String initialDecision,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ReviewRegistrationDialog(
        apiClient: widget.apiClient,
        registration: reg,
        decision: initialDecision,
      ),
    );
    if (ok == true && mounted) {
      _fetchRegistrations();
    }
  }

  Future<void> _openIssuePassDialog(ParkingRegistration reg) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _IssueMonthlyPassDialog(
        apiClient: widget.apiClient,
        registration: reg,
      ),
    );
    if (ok == true && mounted) {
      _fetchRegistrations();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              SizedBox(
                width: 230,
                child: DropdownButtonFormField<String?>(
                  initialValue: _filterStatus,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Trạng thái hồ sơ',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: null, child: Text('Tất cả')),
                    DropdownMenuItem(
                      value: 'PENDING',
                      child: Text('PENDING (Chờ duyệt)'),
                    ),
                    DropdownMenuItem(
                      value: 'APPROVED',
                      child: Text('APPROVED (Đã duyệt)'),
                    ),
                    DropdownMenuItem(
                      value: 'REJECTED',
                      child: Text('REJECTED (Từ chối)'),
                    ),
                    DropdownMenuItem(
                      value: 'CANCELLED',
                      child: Text('CANCELLED (Đã hủy)'),
                    ),
                    DropdownMenuItem(
                      value: 'ENDED',
                      child: Text('ENDED (Hết hạn)'),
                    ),
                  ],
                  onChanged: (v) {
                    setState(() => _filterStatus = v);
                    _fetchRegistrations();
                  },
                ),
              ),
              OutlinedButton.icon(
                onPressed: _loading ? null : _fetchRegistrations,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Làm mới'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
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
                style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 12),
              ),
            ),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _items.isEmpty
                  ? const Center(
                      child: Text(
                        'Không có đăng ký gửi xe nào.',
                        style: TextStyle(color: Color(0xFF64748B)),
                      ),
                    )
                  : ListView.separated(
                      itemCount: _items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final item = _items[index];
                        final badge = _registrationStatusStyle(item.status);
                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 10,
                                runSpacing: 8,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        item.licensePlate,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF0F172A),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF1F5F9),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          '${item.vehicleType} · Căn ${item.apartmentNumber}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFF334155),
                                          ),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: badge.$1,
                                          borderRadius:
                                              BorderRadius.circular(20),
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
                                    ],
                                  ),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      if (item.status == 'PENDING') ...[
                                        if (item.vehicleType == 'CAR')
                                          FilledButton(
                                            onPressed: () => _openReviewDialog(
                                              item,
                                              'APPROVED',
                                            ),
                                            style: FilledButton.styleFrom(
                                              backgroundColor:
                                                  const Color(0xFF15803D),
                                            ),
                                            child: const Text('Duyệt'),
                                          ),
                                        OutlinedButton(
                                          onPressed: () => _openReviewDialog(
                                            item,
                                            'REJECTED',
                                          ),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor:
                                                const Color(0xFFB91C1C),
                                          ),
                                          child: const Text('Từ chối'),
                                        ),
                                      ],
                                      if (item.status == 'APPROVED' && item.vehicleType == 'CAR')
                                        FilledButton.icon(
                                          onPressed: () =>
                                              _openIssuePassDialog(item),
                                          style: FilledButton.styleFrom(
                                            backgroundColor:
                                                const Color(0xFF1E3A5F),
                                          ),
                                          icon: const Icon(
                                            Icons.confirmation_number_outlined,
                                            size: 16,
                                          ),
                                          label: const Text('Cấp vé tháng'),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Hiệu lực đề nghị: ${item.requestedStartDate} · '
                                'Hãng/Màu: ${item.brand ?? '-'} / ${item.color ?? '-'}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                              if (item.reviewNote != null &&
                                  item.reviewNote!.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Ghi chú duyệt: ${item.reviewNote}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF334155),
                                  ),
                                ),
                              ],
                              if (item.monthlyPasses.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: item.monthlyPasses
                                      .map(
                                        (p) => Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFEFF6FF),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            border: Border.all(
                                              color: const Color(0xFFBFDBFE),
                                            ),
                                          ),
                                          child: Text(
                                            'Vé ${p.passNumber} · ${_vietnamTimeLabel(p.validFrom)} '
                                            'đến trước ${_vietnamTimeLabel(p.validUntil)} (giờ VN) · ${p.status}',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: Color(0xFF1D4ED8),
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}

class _ReviewRegistrationDialog extends StatefulWidget {
  final ApiClient apiClient;
  final ParkingRegistration registration;
  final String decision;

  const _ReviewRegistrationDialog({
    required this.apiClient,
    required this.registration,
    required this.decision,
  });

  @override
  State<_ReviewRegistrationDialog> createState() =>
      _ReviewRegistrationDialogState();
}

class _ReviewRegistrationDialogState extends State<_ReviewRegistrationDialog> {
  final _noteCtrl = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final note = _noteCtrl.text.trim();
    if (widget.decision == 'REJECTED' && note.isEmpty) {
      setState(() => _error = 'Từ chối hồ sơ bắt buộc phải nhập lý do.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final body = <String, dynamic>{'decision': widget.decision};
    if (note.isNotEmpty) body['note'] = note;

    try {
      await widget.apiClient.post(
        '/parking-registrations/${widget.registration.id}/review',
        body: body,
      );
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.code == 'REGISTRATION_NOT_PENDING'
              ? 'Hồ sơ không còn ở trạng thái PENDING.'
              : e.message;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể xử lý hồ sơ gửi xe.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isApprove = widget.decision == 'APPROVED';
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isApprove
                    ? 'Duyệt đăng ký ${widget.registration.licensePlate}'
                    : 'Từ chối đăng ký ${widget.registration.licensePlate}',
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                'Căn hộ ${widget.registration.apartmentNumber} · ${widget.registration.vehicleType}',
                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 12),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      color: Color(0xFFB91C1C),
                      fontSize: 12,
                    ),
                  ),
                ),
              TextField(
                controller: _noteCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText:
                      isApprove ? 'Ghi chú (tùy chọn)' : 'Lý do từ chối *',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed:
                        _submitting ? null : () => Navigator.pop(context, false),
                    child: const Text('Hủy'),
                  ),
                  FilledButton(
                    onPressed: _submitting ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: isApprove
                          ? const Color(0xFF15803D)
                          : const Color(0xFFB91C1C),
                    ),
                    child: Text(
                      _submitting
                          ? 'Đang gửi...'
                          : (isApprove ? 'Xác nhận duyệt' : 'Xác nhận từ chối'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IssueMonthlyPassDialog extends StatefulWidget {
  final ApiClient apiClient;
  final ParkingRegistration registration;

  const _IssueMonthlyPassDialog({
    required this.apiClient,
    required this.registration,
  });

  @override
  State<_IssueMonthlyPassDialog> createState() =>
      _IssueMonthlyPassDialogState();
}

class _IssueMonthlyPassDialogState extends State<_IssueMonthlyPassDialog> {
  late final TextEditingController _periodCtrl;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now().toUtc().add(_vietnamOffset);
    final requested = DateTime.tryParse(
      '${widget.registration.requestedStartDate}T00:00:00Z',
    );
    final initial = requested != null && requested.isAfter(now) ? requested : now;
    final month = initial.month.toString().padLeft(2, '0');
    _periodCtrl = TextEditingController(text: '${initial.year}-$month');
  }

  @override
  void dispose() {
    _periodCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final period = _periodCtrl.text.trim();
    if (!RegExp(r'^(?!0000)\d{4}-(0[1-9]|1[0-2])$').hasMatch(period)) {
      setState(() => _error = 'Kỳ vé phải theo định dạng YYYY-MM (VD: 2026-05).');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.apiClient.post(
        '/parking-registrations/${widget.registration.id}/monthly-passes',
        body: {'period': period},
      );
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        final periodReason = e.reasonFor('period');
        setState(() {
          if (e.code == 'REGISTRATION_NOT_APPROVED') {
            _error = 'Hồ sơ chưa được duyệt (APPROVED).';
          } else if (periodReason == 'BEFORE_REQUESTED_START_MONTH') {
            _error =
                'Kỳ vé ($period) sớm hơn tháng bắt đầu đề nghị (${widget.registration.requestedStartDate}).';
          } else {
            _error = periodReason ?? e.message;
          }
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể cấp vé tháng.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Cấp vé tháng - ${widget.registration.licensePlate}',
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                'Ngày bắt đầu đề nghị: ${widget.registration.requestedStartDate}',
                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 10),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      color: Color(0xFFB91C1C),
                      fontSize: 12,
                    ),
                  ),
                ),
              TextField(
                controller: _periodCtrl,
                decoration: const InputDecoration(
                  labelText: 'Kỳ áp dụng (YYYY-MM) *',
                  hintText: '2026-05',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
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
                    child: Text(_submitting ? 'Đang cấp...' : 'Cấp vé'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AreasAndSessionsSubTab extends StatefulWidget {
  final ApiClient apiClient;
  const _AreasAndSessionsSubTab({required this.apiClient});

  @override
  State<_AreasAndSessionsSubTab> createState() =>
      _AreasAndSessionsSubTabState();
}

class _AreasAndSessionsSubTabState extends State<_AreasAndSessionsSubTab> {
  bool _loading = true;
  String? _error;
  List<ParkingArea> _areas = const [];
  List<ParkingSession> _sessions = const [];

  String? _filterOpen;
  String? _filterAreaId;
  final _plateCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _plateCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.apiClient.get('/parking-areas'),
        widget.apiClient.get(_buildSessionsPath()),
      ]);
      if (!mounted) return;
      final rawAreas = (results[0]['data'] as List<dynamic>?) ?? const [];
      final rawSessions = (results[1]['data'] as List<dynamic>?) ?? const [];
      setState(() {
        _areas = rawAreas
            .map((e) => ParkingArea.fromJson(e as Map<String, dynamic>))
            .toList();
        _sessions = rawSessions
            .map((e) => ParkingSession.fromJson(e as Map<String, dynamic>))
            .toList();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không thể tải dữ liệu khu đỗ và lượt xe.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _buildSessionsPath() {
    final params = <String, String>{};
    if (_filterOpen != null) params['open'] = _filterOpen!;
    if (_filterAreaId != null) params['areaId'] = _filterAreaId!;
    final plate = _plateCtrl.text.trim();
    if (plate.isNotEmpty) params['licensePlate'] = plate;
    return params.isEmpty
        ? '/parking-sessions'
        : '/parking-sessions?${Uri(queryParameters: params).query}';
  }

  Future<void> _fetchSessionsOnly() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.apiClient.get(_buildSessionsPath());
      final raw = (res['data'] as List<dynamic>?) ?? const [];
      if (!mounted) return;
      setState(() {
        _sessions = raw
            .map((e) => ParkingSession.fromJson(e as Map<String, dynamic>))
            .toList();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không thể lọc lượt ra vào.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openCheckInDialog() async {
    final created = await showDialog<ParkingSession>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CheckInDialog(
        apiClient: widget.apiClient,
        areas: _areas.where((area) => area.status == 'ACTIVE').toList(),
      ),
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã ghi nhận ${created.licensePlate} vào khu ${created.areaCode} (${created.ticketCode}).',
          ),
        ),
      );
      _loadAll();
    }
  }

  Future<void> _openCheckOutDialog(ParkingSession session) async {
    final finished = await showDialog<ParkingSession>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CheckOutDialog(
        apiClient: widget.apiClient,
        session: session,
      ),
    );
    if (finished != null && mounted) {
      final feeText = finished.collectedAmount ?? finished.fee ?? '0';
      final receipt = finished.receiptNumber != null
          ? ' · Phiếu ${finished.receiptNumber}'
          : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã cho ${finished.licensePlate} ra bãi · Thu: $feeText đ$receipt.',
          ),
        ),
      );
      _loadAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 190,
                child: DropdownButtonFormField<String?>(
                  initialValue: _filterOpen,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Tình trạng lượt',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: null, child: Text('Tất cả')),
                    DropdownMenuItem(
                      value: 'true',
                      child: Text('Đang trong bãi'),
                    ),
                    DropdownMenuItem(value: 'false', child: Text('Đã ra bãi')),
                  ],
                  onChanged: (v) {
                    setState(() => _filterOpen = v);
                    _fetchSessionsOnly();
                  },
                ),
              ),
              SizedBox(
                width: 210,
                child: DropdownButtonFormField<String?>(
                  initialValue: _filterAreaId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Khu đỗ',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Tất cả')),
                    ..._areas.map(
                      (a) => DropdownMenuItem(
                        value: a.id,
                        child: Text('${a.code} (${a.floor})'),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    setState(() => _filterAreaId = v);
                    _fetchSessionsOnly();
                  },
                ),
              ),
              SizedBox(
                width: 200,
                child: TextField(
                  controller: _plateCtrl,
                  onSubmitted: (_) => _fetchSessionsOnly(),
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Biển số xe',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _loading ? null : _fetchSessionsOnly,
                icon: const Icon(Icons.search, size: 16),
                label: const Text('Tìm lượt'),
              ),
              OutlinedButton.icon(
                onPressed: _loading ? null : _loadAll,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Làm mới'),
              ),
              FilledButton.icon(
                onPressed: _loading ? null : _openCheckInDialog,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF1E3A5F),
                ),
                icon: const Icon(Icons.login, size: 16),
                label: const Text('Xe vào bãi'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              _error!,
              style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 12),
            ),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  children: [
                    const Text(
                      'Sức chứa các khu đỗ xe',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_areas.isEmpty)
                      const Text(
                        'Chưa có dữ liệu khu đỗ.',
                        style: TextStyle(color: Color(0xFF64748B)),
                      )
                    else
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: _areas
                            .map(
                              (a) => Container(
                                width: 250,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${a.code} · ${a.name}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Tầng ${a.floor} · ${a.vehicleType} · ${a.status}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF64748B),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Đang đỗ: ${a.occupied}/${a.capacity} · Trống: ${a.available}',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF1E3A5F),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    const SizedBox(height: 20),
                    const Text(
                      'Danh sách lượt xe vào/ra',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_sessions.isEmpty)
                      const Text(
                        'Không có lượt xe phù hợp.',
                        style: TextStyle(color: Color(0xFF64748B)),
                      )
                    else
                      ..._sessions.map(
                        (s) => Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: const Color(0xFFE2E8F0),
                            ),
                          ),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            runSpacing: 6,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${s.licensePlate} (${s.vehicleType}) · Khu ${s.areaCode}${s.spaceCode != null ? ' · Ô ${s.spaceCode}' : ''}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Loại vé: ${s.ticketCode} · Vào: ${s.entryTime}'
                                    '${s.exitTime != null ? ' · Ra: ${s.exitTime}' : ' · Đang trong bãi'}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ),
                              Wrap(
                                spacing: 10,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    s.fee != null
                                        ? 'Phí: ${s.fee} đ${s.receiptNumber != null ? ' · ${s.receiptNumber}' : ''}'
                                        : (s.exitTime == null
                                            ? 'Chưa thu'
                                            : 'Vé tháng (0 đ)'),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                  if (s.exitTime == null)
                                    FilledButton.icon(
                                      onPressed: () => _openCheckOutDialog(s),
                                      style: FilledButton.styleFrom(
                                        backgroundColor:
                                            const Color(0xFFB45309),
                                      ),
                                      icon: const Icon(Icons.logout, size: 15),
                                      label: const Text('Xe ra bãi'),
                                    ),
                                ],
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
}

(Color, Color) _registrationStatusStyle(String status) {
  return switch (status) {
    'APPROVED' => (const Color(0xFFDCFCE7), const Color(0xFF166534)),
    'PENDING' => (const Color(0xFFFEF3C7), const Color(0xFF92400E)),
    'REJECTED' => (const Color(0xFFFEE2E2), const Color(0xFF991B1B)),
    _ => (const Color(0xFFF1F5F9), const Color(0xFF475569)),
  };
}

class _CheckInDialog extends StatefulWidget {
  final ApiClient apiClient;
  final List<ParkingArea> areas;

  const _CheckInDialog({
    required this.apiClient,
    required this.areas,
  });

  @override
  State<_CheckInDialog> createState() => _CheckInDialogState();
}

class _CheckInDialogState extends State<_CheckInDialog> {
  final _plateCtrl = TextEditingController();
  final _spaceCtrl = TextEditingController();
  String? _areaId;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.areas.isNotEmpty) {
      final firstActive = widget.areas.firstWhere(
        (a) => a.status == 'ACTIVE' && a.available > 0,
        orElse: () => widget.areas.first,
      );
      _areaId = firstActive.id;
    }
  }

  @override
  void dispose() {
    _plateCtrl.dispose();
    _spaceCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final plate = _plateCtrl.text.trim();
    final space = _spaceCtrl.text.trim().toUpperCase();
    if (plate.isEmpty || _areaId == null) {
      setState(() => _error = 'Vui lòng nhập biển số và chọn khu đỗ.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final body = <String, dynamic>{
      'licensePlate': plate,
      'areaId': _areaId,
      'vehicleType': 'CAR',
      if (space.isNotEmpty) 'spaceCode': space,
    };

    try {
      final res = await widget.apiClient.post(
        '/parking-sessions/check-in',
        body: body,
      );
      final session = ParkingSession.fromJson(
        res['data'] as Map<String, dynamic>,
      );
      if (mounted) Navigator.pop(context, session);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = switch (e.code) {
          'VEHICLE_ALREADY_INSIDE' =>
            'Xe "$plate" hiện đang ở trong bãi, chưa có lượt ra.',
          'AREA_FULL' => 'Khu đỗ đã hết chỗ trống.',
          'WRONG_AREA' => 'Loại xe không khớp với khu đỗ đã chọn.',
          'VEHICLE_TYPE_MISMATCH' =>
            'Biển số này đã được ghi nhận cho loại xe khác.',
          'AREA_CLOSED' => 'Khu đỗ hiện đang đóng hoặc bảo trì.',
          'SPACE_UNAVAILABLE' => 'Ô đỗ đã chọn không khả dụng.',
          _ => e.message,
        };
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể ghi nhận xe vào bãi.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Ghi nhận ô tô vào bãi',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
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
              if (widget.areas.isEmpty)
                const Text(
                  'Hiện chưa có hầm ô tô nào mở cửa.',
                  style: TextStyle(color: Color(0xFF64748B)),
                )
              else ...[
                TextField(
                  controller: _plateCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Biển số xe *',
                    hintText: 'VD: 30A-999.99',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _areaId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Khu đỗ xe *',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: widget.areas
                      .map(
                        (a) => DropdownMenuItem(
                          value: a.id,
                          child: Text('${a.name} · còn ${a.available} chỗ'),
                        ),
                      )
                      .toList(),
                  onChanged: _submitting
                      ? null
                      : (v) => setState(() => _areaId = v),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _spaceCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Mã ô đỗ (tùy chọn)',
                    hintText: 'VD: C01',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: _submitting
                        ? null
                        : () => Navigator.pop(context),
                    child: const Text('Hủy'),
                  ),
                  if (widget.areas.isNotEmpty)
                    FilledButton(
                      onPressed: _submitting ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF1E3A5F),
                      ),
                      child: Text(
                        _submitting ? 'Đang ghi nhận...' : 'Xác nhận vào bãi',
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckOutDialog extends StatefulWidget {
  final ApiClient apiClient;
  final ParkingSession session;

  const _CheckOutDialog({
    required this.apiClient,
    required this.session,
  });

  @override
  State<_CheckOutDialog> createState() => _CheckOutDialogState();
}

class _CheckOutDialogState extends State<_CheckOutDialog> {
  bool _submitting = false;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final res = await widget.apiClient.post(
        '/parking-sessions/${widget.session.id}/check-out',
        body: {},
      );
      final updated =
          ParkingSession.fromJson(res['data'] as Map<String, dynamic>);
      if (mounted) Navigator.pop(context, updated);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.code == 'SESSION_NOT_FOUND'
              ? 'Không tìm thấy lượt gửi xe này.'
              : e.message;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể ghi nhận xe ra bãi.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Xác nhận xe ra bãi — ${s.licensePlate}',
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Text(
                'Khu ${s.areaCode}${s.spaceCode != null ? ' · Ô ${s.spaceCode}' : ''} · Loại vé ${s.ticketCode}',
                style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
              ),
              const SizedBox(height: 6),
              const Text(
                'Hệ thống sẽ tự tính phí (miễn phí nếu vé tháng còn hiệu lực, hoặc thu một lượt tiền mặt nếu vé lượt / vé hết hạn) và giải phóng ô đỗ.',
                style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style:
                      const TextStyle(color: Color(0xFFB91C1C), fontSize: 12),
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: _submitting ? null : () => Navigator.pop(context),
                    child: const Text('Hủy'),
                  ),
                  FilledButton(
                    onPressed: _submitting ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFB45309),
                    ),
                    child: Text(
                      _submitting ? 'Đang xử lý...' : 'Xác nhận ra & Thu phí',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
