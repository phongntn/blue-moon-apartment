import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';

class HomeownerAccountRecord {
  final String id;
  final String username;
  final String displayName;
  final String role;
  final String status;

  HomeownerAccountRecord({
    required this.id,
    required this.username,
    required this.displayName,
    required this.role,
    required this.status,
  });

  factory HomeownerAccountRecord.fromJson(Map<String, dynamic> json) {
    return HomeownerAccountRecord(
      id: json['id'].toString(),
      username: json['username'] as String,
      displayName: json['displayName'] as String,
      role: json['role'] as String,
      status: json['status'] as String,
    );
  }
}

class AccountsView extends StatefulWidget {
  final ApiClient apiClient;
  const AccountsView({super.key, required this.apiClient});

  @override
  State<AccountsView> createState() => _AccountsViewState();
}

class _AccountsViewState extends State<AccountsView> {
  final _createFormKey = GlobalKey<FormState>();
  final _usernameCtrl = TextEditingController();
  final _displayNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  final _lockFormKey = GlobalKey<FormState>();
  final _lockIdCtrl = TextEditingController();

  bool _obscurePassword = true;
  bool _creating = false;
  String? _createError;
  HomeownerAccountRecord? _lastCreated;

  bool _locking = false;
  String? _lockError;
  String? _lockSuccess;

  final List<HomeownerAccountRecord> _sessionAccounts = [];

  final _searchQueryCtrl = TextEditingController();
  String? _filterRole = 'HOMEOWNER';
  String? _filterStatus;
  bool _searchingDirectory = false;
  String? _directoryError;
  List<HomeownerAccountRecord> _directoryAccounts = const [];
  int _directoryTotal = 0;
  int _page = 1;
  int _requestedPage = 1;
  int _directoryRequestId = 0;
  static const int _pageSize = 20;

  @override
  void initState() {
    super.initState();
    _fetchDirectory(silent: true);
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _displayNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passwordCtrl.dispose();
    _lockIdCtrl.dispose();
    _searchQueryCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchDirectory({bool silent = false, int? targetPage}) async {
    final requestId = ++_directoryRequestId;
    var nextPage = targetPage ?? _requestedPage;
    _requestedPage = nextPage;
    setState(() {
      _searchingDirectory = true;
      if (!silent) _directoryError = null;
    });

    final params = <String, String>{
      'pageSize': '$_pageSize',
    };
    if (_filterRole != null) params['role'] = _filterRole!;
    if (_filterStatus != null) params['status'] = _filterStatus!;
    final q = _searchQueryCtrl.text.trim();
    if (q.isNotEmpty) params['q'] = q;
    try {
      while (true) {
        params['page'] = '$nextPage';
        final query = Uri(queryParameters: params).query;
        final res = await widget.apiClient.get('/accounts?$query');
        if (!mounted || requestId != _directoryRequestId) return;
        final raw = (res['data'] as List<dynamic>?) ?? const [];
        final meta = res['meta'] as Map<String, dynamic>?;
        final total = (meta?['total'] as num?)?.toInt() ?? raw.length;
        final lastPage = total == 0 ? 1 : (total + _pageSize - 1) ~/ _pageSize;
        if (total > 0 && nextPage > lastPage) {
          nextPage = lastPage;
          _requestedPage = nextPage;
          continue;
        }
        setState(() {
          _page =
              total == 0 ? 1 : (meta?['page'] as num?)?.toInt() ?? nextPage;
          _requestedPage = _page;
          _directoryAccounts = raw
              .map(
                (e) =>
                    HomeownerAccountRecord.fromJson(e as Map<String, dynamic>),
              )
              .toList();
          _directoryTotal = total;
        });
        break;
      }
    } on ApiException catch (e) {
      if (mounted && requestId == _directoryRequestId && !silent) {
        setState(() => _directoryError = e.message);
      }
    } catch (_) {
      if (mounted && requestId == _directoryRequestId && !silent) {
        setState(() => _directoryError = 'Không thể tra cứu tài khoản.');
      }
    } finally {
      if (mounted && requestId == _directoryRequestId) {
        setState(() => _searchingDirectory = false);
      }
    }
  }

  Future<void> _createAccount() async {
    if (!_createFormKey.currentState!.validate()) return;
    setState(() {
      _creating = true;
      _createError = null;
      _lastCreated = null;
    });

    final phone = _phoneCtrl.text.trim();
    final body = <String, dynamic>{
      'username': _usernameCtrl.text.trim(),
      'displayName': _displayNameCtrl.text.trim(),
      'email': _emailCtrl.text.trim(),
      'password': _passwordCtrl.text,
      if (phone.isNotEmpty) 'phoneNumber': phone,
    };

    try {
      final res = await widget.apiClient.post('/accounts', body: body);
      final created = HomeownerAccountRecord.fromJson(
        res['data'] as Map<String, dynamic>,
      );
      if (!mounted) return;
      setState(() {
        _lastCreated = created;
        _upsertSessionAccount(created);
        _usernameCtrl.clear();
        _displayNameCtrl.clear();
        _emailCtrl.clear();
        _phoneCtrl.clear();
        _passwordCtrl.clear();
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _createError = _mapCreateError(e));
    } catch (_) {
      if (mounted) {
        setState(() {
          _createError = 'Không thể kết nối máy chủ. Vui lòng thử lại.';
        });
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  String _mapCreateError(ApiException e) {
    if (e.code == 'ACCOUNT_ALREADY_EXISTS') {
      return 'Username hoặc email đã được sử dụng. Vui lòng chọn thông tin khác.';
    }
    if (e.code == 'INVALID_INPUT') {
      return 'Thông tin tài khoản chưa hợp lệ (kiểm tra email và mật khẩu ≥ 12 ký tự).';
    }
    return e.message;
  }

  Future<void> _updateAccountStatus(
    String accountId,
    String targetStatus,
  ) async {
    final isLock = targetStatus == 'LOCKED';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isLock
              ? 'Khóa tài khoản #$accountId?'
              : 'Mở khóa tài khoản #$accountId?',
        ),
        content: Text(
          isLock
              ? 'Tài khoản này sẽ không thể đăng nhập và mọi phiên đang hoạt động sẽ bị thu hồi ngay lập tức. Hồ sơ căn hộ và cư trú vẫn được giữ nguyên.'
              : 'Tài khoản này sẽ được chuyển về ACTIVE và có thể đăng nhập lại. Các phiên đã thu hồi trước đó vẫn giữ nguyên.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor:
                  isLock ? const Color(0xFFDC2626) : const Color(0xFF15803D),
            ),
            child: Text(isLock ? 'Xác nhận khóa' : 'Xác nhận mở khóa'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _locking = true;
      _lockError = null;
      _lockSuccess = null;
    });

    try {
      final res = await widget.apiClient.patch(
        '/accounts/$accountId/status',
        body: {'status': targetStatus},
      );
      final updated = HomeownerAccountRecord.fromJson(
        res['data'] as Map<String, dynamic>,
      );
      if (!mounted) return;
      setState(() {
        _upsertSessionAccount(updated);
        _lockSuccess =
            'Tài khoản #${updated.id} (${updated.username}) đang ở trạng thái ${updated.status}.';
        _lockIdCtrl.clear();
      });
      await _fetchDirectory();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _lockError = _mapLockError(e, isLock: isLock));
    } catch (_) {
      if (mounted) {
        setState(() {
          _lockError = 'Không thể kết nối máy chủ. Vui lòng thử lại.';
        });
      }
    } finally {
      if (mounted) setState(() => _locking = false);
    }
  }

  String _mapLockError(ApiException e, {required bool isLock}) {
    switch (e.code) {
      case 'ACCOUNT_NOT_FOUND':
        return 'Không tìm thấy tài khoản Chủ nhà (HOMEOWNER) với ID này.';
      case 'ACCOUNT_STATUS_CONFLICT':
        final action = isLock ? 'khóa' : 'mở khóa';
        return 'Tài khoản đang ở trạng thái INACTIVE, không thể $action.';
      default:
        return e.message;
    }
  }

  void _upsertSessionAccount(HomeownerAccountRecord account) {
    final idx = _sessionAccounts.indexWhere((a) => a.id == account.id);
    if (idx >= 0) {
      _sessionAccounts[idx] = account;
    } else {
      _sessionAccounts.insert(0, account);
    }
  }

  Future<void> _copyId(String id) async {
    await Clipboard.setData(ClipboardData(text: id));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Đã sao chép ID tài khoản #$id.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Quản lý Tài khoản Chủ nhà',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Tạo tài khoản HOMEOWNER (AUTH-02) và khóa tài khoản (BE-08). Dùng ID tài khoản để gán vào căn hộ.',
            style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 20),

          Expanded(
            child: ListView(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: _buildCreateAccountCard()),
                    const SizedBox(width: 20),
                    Expanded(flex: 5, child: _buildLockAccountCard()),
                  ],
                ),
                const SizedBox(height: 24),
                _buildSessionAccountsSection(),
                const SizedBox(height: 24),
                _buildDirectorySection(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCreateAccountCard() {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Form(
        key: _createFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Tạo tài khoản Chủ nhà mới (POST /accounts)',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1E293B),
              ),
            ),
            const SizedBox(height: 14),

            if (_createError != null) ...[
              _Banner(
                message: _createError!,
                isError: true,
              ),
              const SizedBox(height: 14),
            ],

            if (_lastCreated != null) ...[
              _Banner(
                message:
                    'Tạo thành công tài khoản #${_lastCreated!.id} (${_lastCreated!.username} · ${_lastCreated!.status}). Có thể dùng ID #${_lastCreated!.id} để gán căn hộ.',
                isError: false,
              ),
              const SizedBox(height: 14),
            ],

            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _usernameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Username *',
                      hintText: 'VD: linh_a201',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) {
                      final val = v?.trim() ?? '';
                      if (val.isEmpty || val.length > 100) {
                        return 'Nhập username (1–100 ký tự).';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _displayNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Tên hiển thị *',
                      hintText: 'VD: Nguyễn Thị Linh',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) {
                      final val = v?.trim() ?? '';
                      if (val.isEmpty || val.length > 150) {
                        return 'Nhập tên hiển thị (1–150 ký tự).';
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
                    controller: _emailCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Email *',
                      hintText: 'VD: linh@example.com',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) {
                      final val = v?.trim() ?? '';
                      if (val.isEmpty || !val.contains('@')) {
                        return 'Nhập email hợp lệ.';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _phoneCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Số điện thoại',
                      hintText: 'Không bắt buộc',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) {
                      final val = v?.trim() ?? '';
                      if (val.length > 30) {
                        return 'Tối đa 30 ký tự.';
                      }
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            TextFormField(
              controller: _passwordCtrl,
              obscureText: _obscurePassword,
              decoration: InputDecoration(
                labelText: 'Mật khẩu khởi tạo *',
                helperText:
                    'Bắt buộc tối thiểu 12 ký tự và tối đa 72 byte UTF-8.',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
              validator: (v) {
                final val = v ?? '';
                if (val.length < 12) {
                  return 'Mật khẩu cần ít nhất 12 ký tự.';
                }
                if (utf8.encode(val).length > 72) {
                  return 'Mật khẩu vượt quá giới hạn 72 byte UTF-8.';
                }
                return null;
              },
            ),
            const SizedBox(height: 18),

            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _creating ? null : _createAccount,
                icon: const Icon(Icons.person_add_alt_1, size: 18),
                label: Text(_creating ? 'Đang tạo...' : 'Tạo tài khoản'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF263852),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLockAccountCard() {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Form(
        key: _lockFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Khóa / Mở khóa tài khoản Chủ nhà (PATCH /accounts/{id}/status)',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1E293B),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Chuyển trạng thái giữa ACTIVE và LOCKED. Khóa thu hồi phiên hiện có; mở khóa cho phép đăng nhập lại.',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 16),

            if (_lockError != null) ...[
              _Banner(message: _lockError!, isError: true),
              const SizedBox(height: 14),
            ],

            if (_lockSuccess != null) ...[
              _Banner(message: _lockSuccess!, isError: false),
              const SizedBox(height: 14),
            ],

            TextFormField(
              controller: _lockIdCtrl,
              decoration: const InputDecoration(
                labelText: 'ID Tài khoản Chủ nhà *',
                hintText: 'VD: 12',
                border: OutlineInputBorder(),
              ),
              validator: (v) {
                final val = v?.trim() ?? '';
                if (!RegExp(r'^[1-9][0-9]{0,18}$').hasMatch(val)) {
                  return 'Nhập ID tài khoản là số nguyên dương hợp lệ.';
                }
                return null;
              },
            ),
            const SizedBox(height: 18),

            Wrap(
              alignment: WrapAlignment.end,
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _locking
                      ? null
                      : () {
                          if (_lockFormKey.currentState!.validate()) {
                            _updateAccountStatus(
                              _lockIdCtrl.text.trim(),
                              'ACTIVE',
                            );
                          }
                        },
                  icon: const Icon(Icons.lock_open_outlined, size: 18),
                  label: const Text('Mở khóa (ACTIVE)'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF15803D),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                ),
                FilledButton.icon(
                  onPressed: _locking
                      ? null
                      : () {
                          if (_lockFormKey.currentState!.validate()) {
                            _updateAccountStatus(
                              _lockIdCtrl.text.trim(),
                              'LOCKED',
                            );
                          }
                        },
                  icon: const Icon(Icons.lock_outline, size: 18),
                  label: Text(_locking ? 'Đang xử lý...' : 'Khóa tài khoản'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFDC2626),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDirectorySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Tra cứu tài khoản trong hệ thống (BE-19 · Tổng: $_directoryTotal)',
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: Color(0xFF1E293B),
          ),
        ),
        const SizedBox(height: 8),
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
                width: 240,
                child: TextField(
                  controller: _searchQueryCtrl,
                  onSubmitted: (_) => _fetchDirectory(targetPage: 1),
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Từ khóa (username, tên, email)',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              SizedBox(
                width: 170,
                child: DropdownButtonFormField<String?>(
                  initialValue: _filterRole,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Vai trò',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: null, child: Text('Tất cả')),
                    DropdownMenuItem(
                        value: 'HOMEOWNER', child: Text('HOMEOWNER')),
                    DropdownMenuItem(value: 'ADMIN', child: Text('ADMIN')),
                    DropdownMenuItem(
                        value: 'TECHNICIAN', child: Text('TECHNICIAN')),
                    DropdownMenuItem(value: 'GUARD', child: Text('GUARD')),
                  ],
                  onChanged: (v) {
                    setState(() => _filterRole = v);
                    _fetchDirectory(targetPage: 1);
                  },
                ),
              ),
              SizedBox(
                width: 160,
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
                    DropdownMenuItem(value: 'ACTIVE', child: Text('ACTIVE')),
                    DropdownMenuItem(value: 'LOCKED', child: Text('LOCKED')),
                    DropdownMenuItem(
                        value: 'INACTIVE', child: Text('INACTIVE')),
                  ],
                  onChanged: (v) {
                    setState(() => _filterStatus = v);
                    _fetchDirectory(targetPage: 1);
                  },
                ),
              ),
              FilledButton.icon(
                onPressed: _searchingDirectory
                    ? null
                    : () => _fetchDirectory(targetPage: 1),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF263852),
                ),
                icon: const Icon(Icons.search, size: 16),
                label: Text(_searchingDirectory ? 'Đang tìm...' : 'Tra cứu'),
              ),
            ],
          ),
        ),
        if (_directoryError != null) ...[
          const SizedBox(height: 8),
          _Banner(message: _directoryError!, isError: true),
        ],
        if (_directoryAccounts.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: Column(
              children: _directoryAccounts
                  .map(
                    (acc) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: const BoxDecoration(
                        border: Border(
                          top: BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(flex: 1, child: Text('#${acc.id}')),
                          Expanded(flex: 2, child: Text(acc.username)),
                          Expanded(flex: 2, child: Text(acc.displayName)),
                          Expanded(flex: 2, child: Text(acc.role)),
                          Expanded(
                            flex: 2,
                            child: Text(
                              acc.status,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: acc.status == 'ACTIVE'
                                    ? const Color(0xFF15803D)
                                    : const Color(0xFFB91C1C),
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Wrap(
                              spacing: 4,
                              children: [
                                TextButton.icon(
                                  onPressed: () => _copyId(acc.id),
                                  icon: const Icon(Icons.copy, size: 15),
                                  label: const Text('Copy ID'),
                                ),
                                if (acc.role == 'HOMEOWNER' &&
                                    acc.status == 'ACTIVE')
                                  TextButton(
                                    onPressed: _locking
                                        ? null
                                        : () => _updateAccountStatus(
                                              acc.id,
                                              'LOCKED',
                                            ),
                                    style: TextButton.styleFrom(
                                      foregroundColor: const Color(0xFFDC2626),
                                    ),
                                    child: const Text('Khóa'),
                                  ),
                                if (acc.role == 'HOMEOWNER' &&
                                    acc.status == 'LOCKED')
                                  TextButton(
                                    onPressed: _locking
                                        ? null
                                        : () => _updateAccountStatus(
                                              acc.id,
                                              'ACTIVE',
                                            ),
                                    style: TextButton.styleFrom(
                                      foregroundColor: const Color(0xFF15803D),
                                    ),
                                    child: const Text('Mở khóa'),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          const SizedBox(height: 8),
          Builder(
            builder: (context) {
              final totalPages =
                  (_directoryTotal / _pageSize).ceil().clamp(1, 999999);
              return Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  Text(
                    'Trang $_page / $totalPages ($_directoryTotal tài khoản)',
                    style:
                        const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: (_searchingDirectory || _page <= 1)
                            ? null
                            : () => _fetchDirectory(targetPage: _page - 1),
                        child: const Text('Trang trước'),
                      ),
                      OutlinedButton(
                        onPressed: (_searchingDirectory || _page >= totalPages)
                            ? null
                            : () => _fetchDirectory(targetPage: _page + 1),
                        child: const Text('Trang sau'),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildSessionAccountsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Tài khoản đã tạo / thao tác trong phiên làm việc',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: Color(0xFF1E293B),
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Danh sách các tài khoản vừa tạo hoặc cập nhật trong phiên hiện tại để bạn tiện sao chép ID.',
          style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: _sessionAccounts.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Chưa có tài khoản nào được tạo trong phiên này.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF64748B)),
                  ),
                )
              : Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: const BoxDecoration(
                        color: Color(0xFFE2E8F0),
                        borderRadius:
                            BorderRadius.vertical(top: Radius.circular(9)),
                      ),
                      child: const Row(
                        children: [
                          Expanded(
                            flex: 1,
                            child: Text('ID',
                                style: TextStyle(fontWeight: FontWeight.w600)),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text('Username',
                                style: TextStyle(fontWeight: FontWeight.w600)),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text('Tên hiển thị',
                                style: TextStyle(fontWeight: FontWeight.w600)),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text('Trạng thái',
                                style: TextStyle(fontWeight: FontWeight.w600)),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text('Thao tác',
                                style: TextStyle(fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                    ),
                    ..._sessionAccounts.map(
                      (acc) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: const BoxDecoration(
                          border: Border(
                            top: BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(flex: 1, child: Text('#${acc.id}')),
                            Expanded(flex: 2, child: Text(acc.username)),
                            Expanded(flex: 2, child: Text(acc.displayName)),
                            Expanded(
                              flex: 2,
                              child: Text(
                                acc.status,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: acc.status == 'ACTIVE'
                                      ? const Color(0xFF15803D)
                                      : const Color(0xFFB91C1C),
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 3,
                              child: Row(
                                children: [
                                  TextButton.icon(
                                    onPressed: () => _copyId(acc.id),
                                    icon: const Icon(Icons.copy, size: 15),
                                    label: const Text('Copy ID'),
                                  ),
                                  if (acc.status == 'ACTIVE')
                                    TextButton(
                                      onPressed: _locking
                                          ? null
                                          : () => _updateAccountStatus(
                                                acc.id,
                                                'LOCKED',
                                              ),
                                      style: TextButton.styleFrom(
                                        foregroundColor:
                                            const Color(0xFFDC2626),
                                      ),
                                      child: const Text('Khóa'),
                                    ),
                                  if (acc.status == 'LOCKED')
                                    TextButton(
                                      onPressed: _locking
                                          ? null
                                          : () => _updateAccountStatus(
                                                acc.id,
                                                'ACTIVE',
                                              ),
                                      style: TextButton.styleFrom(
                                        foregroundColor:
                                            const Color(0xFF15803D),
                                      ),
                                      child: const Text('Mở khóa'),
                                    ),
                                ],
                              ),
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

class _Banner extends StatelessWidget {
  final String message;
  final bool isError;
  const _Banner({required this.message, required this.isError});

  @override
  Widget build(BuildContext context) {
    final bg = isError ? const Color(0xFFFEF2F2) : const Color(0xFFF0FDF4);
    final border =
        isError ? const Color(0xFFDC2626) : const Color(0xFF16A34A);
    final fg = isError ? const Color(0xFFB91C1C) : const Color(0xFF166534);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.check_circle_outline,
            color: fg,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12,
                color: fg,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
