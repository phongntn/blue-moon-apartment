import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import 'apartment_models.dart';

enum OwnershipModalResult { updated, reloadRequired }

class OwnershipModal extends StatefulWidget {
  final ApiClient apiClient;
  final ApartmentDetail apartment;

  const OwnershipModal({
    super.key,
    required this.apiClient,
    required this.apartment,
  });

  @override
  State<OwnershipModal> createState() => _OwnershipModalState();
}

class _OwnershipModalState extends State<OwnershipModal> {
  final _formKey = GlobalKey<FormState>();
  final _reasonCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();

  bool _submitting = false;
  bool _searching = false;
  bool _ownershipConflict = false;
  String? _errorMessage;
  String? _lookupError;
  AccountLookupItem? _selectedAccount;
  List<AccountLookupItem> _accounts = const [];

  bool get _isTransfer => widget.apartment.currentOwnership != null;

  @override
  void initState() {
    super.initState();
    _searchAccounts();
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _searchAccounts() async {
    if (_searching || _submitting || _ownershipConflict) return;
    setState(() {
      _searching = true;
      _lookupError = null;
    });
    final params = <String, String>{
      'role': 'HOMEOWNER',
      'status': 'ACTIVE',
      'page': '1',
      'pageSize': '20',
    };
    final q = _searchCtrl.text.trim();
    if (q.isNotEmpty) params['q'] = q;
    final query = Uri(queryParameters: params).query;

    try {
      final res = await widget.apiClient.get('/accounts?$query');
      final raw = (res['data'] as List<dynamic>?) ?? const [];
      if (!mounted) return;
      setState(() {
        _accounts = raw
            .map((e) => AccountLookupItem.fromJson(e as Map<String, dynamic>))
            .toList();
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _accounts = const [];
          _lookupError = 'Không thể tra cứu tài khoản. Vui lòng thử lại.';
        });
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final account = _selectedAccount;
    if (account == null) {
      setState(() => _errorMessage = 'Vui lòng chọn tài khoản chủ nhà.');
      return;
    }
    setState(() {
      _submitting = true;
      _ownershipConflict = false;
      _errorMessage = null;
    });

    final accountId = account.id;
    final reason = _reasonCtrl.text.trim();

    try {
      if (_isTransfer) {
        await widget.apiClient.post(
          '/apartments/${widget.apartment.id}/ownership-transfers',
          body: {
            'expectedAssignmentId':
                widget.apartment.currentOwnership!.assignmentId,
            'homeownerAccountId': accountId,
            'reason': reason,
          },
        );
      } else {
        await widget.apiClient.post(
          '/apartments/${widget.apartment.id}/ownership-assignments',
          body: {'homeownerAccountId': accountId, 'reason': reason},
        );
      }

      if (!mounted) return;
      Navigator.of(context).pop(OwnershipModalResult.updated);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'OWNERSHIP_CHANGED') {
        setState(() {
          _ownershipConflict = true;
          _errorMessage =
              'Chủ hiện tại của căn ${widget.apartment.apartmentNumber} đã thay đổi kể từ lúc bạn mở màn hình. Hệ thống giữ nguyên quyền hiện tại — vui lòng tải lại dữ liệu mới nhất trước khi xác nhận lại.';
        });
      } else {
        setState(() => _errorMessage = _mapErrorMessage(e));
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Không thể kết nối máy chủ. Vui lòng thử lại.';
        });
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _mapErrorMessage(ApiException e) {
    switch (e.code) {
      case 'SAME_HOMEOWNER':
        return 'Tài khoản nhận trùng với chủ hiện tại, vui lòng chọn tài khoản khác.';
      case 'INVALID_HOMEOWNER':
        return 'Tài khoản chủ nhà đã chọn không còn hoạt động. Vui lòng chọn tài khoản khác.';
      case 'APARTMENT_ALREADY_ASSIGNED':
        return 'Căn hộ đã có lịch sử gán chủ. Vui lòng tải lại chi tiết căn để thực hiện chuyển chủ.';
      case 'OWNERSHIP_PERIOD_CONFLICT':
        return 'Thông tin gán chủ bị trùng về thời gian hiệu lực. Vui lòng tải lại chi tiết căn hộ.';
      case 'INVALID_INPUT':
        return 'Dữ liệu không hợp lệ. Kiểm tra tài khoản đã chọn và lý do (1–500 ký tự).';
      default:
        return 'Không thể cập nhật chủ sở hữu. Vui lòng thử lại.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentOwner = widget.apartment.currentOwnership;

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF94A3B8)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _isTransfer
                      ? 'Chuyển chủ căn hộ ${widget.apartment.apartmentNumber}'
                      : 'Gán chủ lần đầu — Căn hộ ${widget.apartment.apartmentNumber}',
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _isTransfer
                      ? 'Chọn chủ sở hữu mới và nhập lý do chuyển chủ.'
                      : 'Chọn chủ sở hữu đầu tiên và nhập lý do gán chủ.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 16),

                if (currentOwner != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: Text(
                      'Chủ hiện tại: ${currentOwner.displayName ?? currentOwner.username ?? 'Chưa có thông tin'}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                if (_errorMessage != null) ...[
                  _buildErrorBanner(),
                  const SizedBox(height: 16),
                ],

                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Chọn tài khoản chủ nhà đang hoạt động',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _searchCtrl,
                              enabled: !_ownershipConflict && !_submitting,
                              onSubmitted: (_) => _searchAccounts(),
                              decoration: const InputDecoration(
                                isDense: true,
                                hintText:
                                    'Tìm theo tên, tên đăng nhập hoặc email...',
                                filled: true,
                                fillColor: Colors.white,
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed:
                                (_searching ||
                                    _ownershipConflict ||
                                    _submitting)
                                ? null
                                : _searchAccounts,
                            child: Text(_searching ? 'Đang tìm...' : 'Tìm'),
                          ),
                        ],
                      ),
                      if (_lookupError != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _lookupError!,
                          style: const TextStyle(color: Color(0xFFB91C1C)),
                        ),
                      ] else if (!_searching && _accounts.isEmpty) ...[
                        const SizedBox(height: 8),
                        const Text('Không tìm thấy tài khoản phù hợp.'),
                      ],
                      if (_accounts.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: _accounts.map((acc) {
                            final isCurrent =
                                _isTransfer &&
                                acc.id == currentOwner?.homeownerAccountId;
                            return ChoiceChip(
                              selected: _selectedAccount?.id == acc.id,
                              label: Text(
                                '${acc.displayName} (${acc.username})'
                                '${isCurrent ? ' · Chủ hiện tại' : ''}',
                                style: const TextStyle(fontSize: 11),
                              ),
                              onSelected:
                                  (isCurrent ||
                                      _ownershipConflict ||
                                      _submitting)
                                  ? null
                                  : (selected) {
                                      setState(() {
                                        _selectedAccount = selected
                                            ? acc
                                            : null;
                                        _errorMessage = null;
                                      });
                                    },
                            );
                          }).toList(),
                        ),
                      ],
                      if (_selectedAccount != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Đã chọn: ${_selectedAccount!.displayName} (${_selectedAccount!.username})',
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                TextFormField(
                  controller: _reasonCtrl,
                  enabled: !_ownershipConflict && !_submitting,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Lý do gán / chuyển chủ *',
                    hintText: 'Ví dụ: Bàn giao cho chủ mới theo hợp đồng...',
                    helperText: 'Nhập tối đa 500 ký tự.',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    final trimmed = v?.trim() ?? '';
                    if (trimmed.isEmpty) {
                      return 'Vui lòng nhập lý do gán / chuyển chủ.';
                    }
                    if (trimmed.length > 500) {
                      return 'Lý do không được vượt quá 500 ký tự.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFAEB),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFD97706)),
                  ),
                  child: Text(
                    _isTransfer
                        ? 'Chủ mới có quyền xem căn hộ ngay sau khi lưu. Chủ cũ sẽ mất quyền truy cập căn hộ này.'
                        : 'Chủ nhà có quyền xem căn hộ ngay sau khi lưu.',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: _submitting
                          ? null
                          : () => Navigator.of(context).pop(null),
                      child: const Text('Hủy'),
                    ),
                    const SizedBox(width: 12),
                    if (!_ownershipConflict)
                      FilledButton(
                        onPressed: _submitting ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF263852),
                        ),
                        child: Text(
                          _submitting
                              ? 'Đang xử lý...'
                              : (_isTransfer
                                    ? 'Xác nhận chuyển chủ'
                                    : 'Xác nhận gán chủ'),
                        ),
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

  Widget _buildErrorBanner() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFDC2626), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.error_outline,
                color: Color(0xFFB91C1C),
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_ownershipConflict) ...[
                      const Text(
                        'Chủ sở hữu đã thay đổi',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFB91C1C),
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      _errorMessage!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFB91C1C),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_ownershipConflict) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () =>
                  Navigator.of(context)
                      .pop(OwnershipModalResult.reloadRequired),
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Tải lại chi tiết căn hộ'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
