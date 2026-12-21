import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import '../apartments/apartment_models.dart';
import 'billing_models.dart';

String _currentPeriod() {
  final now = DateTime.now();
  return '${now.year}-${now.month.toString().padLeft(2, '0')}';
}

class IssueInvoiceModal extends StatefulWidget {
  final ApiClient apiClient;
  final List<ApartmentSummary> apartments;

  const IssueInvoiceModal({
    super.key,
    required this.apiClient,
    required this.apartments,
  });

  @override
  State<IssueInvoiceModal> createState() => _IssueInvoiceModalState();
}

class _IssueInvoiceModalState extends State<IssueInvoiceModal> {
  final _formKey = GlobalKey<FormState>();
  late String _selectedApartmentId;
  final _periodCtrl = TextEditingController(text: _currentPeriod());
  final _dueDateCtrl = TextEditingController();

  bool _loadingPreview = false;
  bool _issuing = false;
  String? _error;
  InvoicePreview? _preview;

  @override
  void initState() {
    super.initState();
    _selectedApartmentId = widget.apartments.first.id;
  }

  @override
  void dispose() {
    _periodCtrl.dispose();
    _dueDateCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchPreview() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loadingPreview = true;
      _error = null;
      _preview = null;
    });

    final period = _periodCtrl.text.trim();
    try {
      final res = await widget.apiClient.get(
        '/apartments/$_selectedApartmentId/invoice-preview?period=$period',
      );
      final preview =
          InvoicePreview.fromJson(res['data'] as Map<String, dynamic>);
      if (!mounted) return;
      setState(() => _preview = preview);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể tải bản xem trước.');
    } finally {
      if (mounted) setState(() => _loadingPreview = false);
    }
  }

  Future<void> _issue() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _issuing = true;
      _error = null;
    });

    final dueDate = _dueDateCtrl.text.trim();
    final body = <String, dynamic>{
      'period': _periodCtrl.text.trim(),
      if (dueDate.isNotEmpty) 'dueDate': dueDate,
    };

    try {
      await widget.apiClient.post(
        '/apartments/$_selectedApartmentId/invoices',
        body: body,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = _mapIssueError(e));
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể phát hành hóa đơn.');
    } finally {
      if (mounted) setState(() => _issuing = false);
    }
  }

  String _mapIssueError(ApiException e) {
    switch (e.code) {
      case 'INVOICE_ALREADY_ISSUED':
        return 'Kỳ này đã phát hành hóa đơn với hạn thanh toán khác.';
      case 'INVOICE_INPUT_MISSING':
        final missingCodes = e.fields.map((f) => f.field).join(', ');
        return 'Thiếu chỉ số hoặc đơn giá cho: $missingCodes. Hãy cập nhật ở tab Điện & Nước.';
      case 'NOTHING_TO_BILL':
        return 'Không có loại phí nào áp dụng cho căn hộ trong kỳ này.';
      default:
        return e.message;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _preview;

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF94A3B8)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 660),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(26),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Lập & Phát hành Hóa đơn Hàng tháng',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Xem trước các khoản phí (Quản lý, Điện, Nước) trước khi phát hành hóa đơn chính thức.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 16),

                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: DropdownButtonFormField<String>(
                        initialValue: _selectedApartmentId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Căn hộ *',
                          border: OutlineInputBorder(),
                        ),
                        items: widget.apartments
                            .map(
                              (a) => DropdownMenuItem(
                                value: a.id,
                                child: Text(
                                  'Căn ${a.apartmentNumber} (${a.area} m²)',
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) {
                            setState(() {
                              _selectedApartmentId = v;
                              _preview = null;
                            });
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _periodCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Kỳ (YYYY-MM) *',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final val = v?.trim() ?? '';
                          if (!RegExp(r'^\d{4}-(0[1-9]|1[0-2])$')
                              .hasMatch(val)) {
                            return 'Dạng YYYY-MM.';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _dueDateCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Hạn TT (tuỳ chọn)',
                          hintText: 'YYYY-MM-DD',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final val = v?.trim() ?? '';
                          if (val.isEmpty) return null;
                          if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(val)) {
                            return 'Dạng YYYY-MM-DD.';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: _loadingPreview ? null : _fetchPreview,
                    icon: const Icon(Icons.preview_outlined, size: 18),
                    label: Text(
                      _loadingPreview
                          ? 'Đang tính toán...'
                          : 'Xem trước hóa đơn (Preview)',
                    ),
                  ),
                ),

                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFDC2626)),
                    ),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFB91C1C),
                      ),
                    ),
                  ),
                ],

                if (p != null) ...[
                  const SizedBox(height: 16),
                  _buildPreviewCard(p),
                ],

                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: _issuing
                          ? null
                          : () => Navigator.of(context).pop(false),
                      child: const Text('Đóng'),
                    ),
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      onPressed:
                          (_issuing || (p != null && !p.issuable)) ? null : _issue,
                      icon: const Icon(Icons.publish_outlined, size: 18),
                      label: Text(
                        _issuing ? 'Đang phát hành...' : 'Xác nhận & Phát hành',
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF263852),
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

  Widget _buildPreviewCard(InvoicePreview p) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              Text(
                'Số HĐ dự kiến: ${p.invoiceNumber}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E293B),
                ),
              ),
              Text(
                p.issuable
                    ? 'Sẵn sàng phát hành'
                    : (p.issuedInvoiceId != null
                        ? 'Đã phát hành (#${p.issuedInvoiceId})'
                        : 'Thiếu dữ liệu'),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: p.issuable
                      ? const Color(0xFF15803D)
                      : const Color(0xFFB91C1C),
                ),
              ),
            ],
          ),
          if (p.missing.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFDC2626)),
              ),
              child: Text(
                p.missing
                    .map(
                      (m) => switch (m.reason) {
                        'READING_MISSING' =>
                          '• ${m.feeCode}: Thiếu chỉ số điện/nước trong kỳ.',
                        'AMOUNT_TOO_LARGE' =>
                          '• ${m.feeCode}: Số tiền vượt giới hạn cho phép.',
                        _ => '• ${m.feeCode}: Thiếu đơn giá áp dụng cho kỳ này.',
                      },
                    )
                    .join('\n'),
                style: const TextStyle(fontSize: 12, color: Color(0xFFB91C1C)),
              ),
            ),
          ],
          if (p.lines.isNotEmpty) ...[
            const SizedBox(height: 12),
            ...p.lines.map(
              (line) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(
                        line.feeCode == 'PARKING_MONTHLY' &&
                                line.description.isNotEmpty
                            ? '${line.feeName ?? line.feeCode} (${line.description})'
                            : (line.feeName ?? line.feeCode),
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        '${line.quantity} ${line.unit} × ${line.unitPrice} đ',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ),
                    Text(
                      '${line.amount} đ',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 18),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 6,
              children: [
                const Text(
                  'TỔNG CỘNG:',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
                Text(
                  '${p.totalAmount} đ',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF263852),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class InvoiceDetailModal extends StatefulWidget {
  final ApiClient apiClient;
  final String invoiceId;

  const InvoiceDetailModal({
    super.key,
    required this.apiClient,
    required this.invoiceId,
  });

  @override
  State<InvoiceDetailModal> createState() => _InvoiceDetailModalState();
}

class _InvoiceDetailModalState extends State<InvoiceDetailModal> {
  bool _loading = true;
  String? _error;
  InvoiceDetail? _detail;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.apiClient.get('/invoices/${widget.invoiceId}');
      if (!mounted) return;
      setState(() {
        _detail = InvoiceDetail.fromJson(res['data'] as Map<String, dynamic>);
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể tải chi tiết hóa đơn.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF94A3B8)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(26),
          child: _loading
              ? const SizedBox(
                  height: 180,
                  child: Center(child: CircularProgressIndicator()),
                )
              : _error != null
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!,
                            style: const TextStyle(color: Color(0xFFB91C1C))),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Đóng'),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Hóa đơn ${d!.invoiceNumber}',
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Căn ${d.apartmentNumber ?? '-'} · Kỳ ${d.period} · Hạn TT: ${d.dueDate} · Trạng thái: ${d.paymentStatus}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(height: 16),
                        ...d.lines.map(
                          (line) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: Text(line.feeName ?? line.feeCode),
                                ),
                                Expanded(
                                  flex: 3,
                                  child: Text(
                                    '${line.quantity} ${line.unit} × ${line.unitPrice}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                                Text(
                                  '${line.amount} đ',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const Divider(height: 22),
                        Text(
                          'Tổng tiền: ${d.totalAmount} đ · Đã thu: ${d.paidAmount} đ\n'
                          'Công nợ còn lại: ${d.outstandingAmount} đ · Chờ xác nhận: ${d.pendingAmount} đ · Có thể thu ngay: ${d.payableAmount} đ',
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: const Text('Đóng'),
                          ),
                        ),
                      ],
                    ),
        ),
      ),
    );
  }
}

class CreatePaymentModal extends StatefulWidget {
  final ApiClient apiClient;
  final InvoiceSummary invoice;

  const CreatePaymentModal({
    super.key,
    required this.apiClient,
    required this.invoice,
  });

  @override
  State<CreatePaymentModal> createState() => _CreatePaymentModalState();
}

class _CreatePaymentModalState extends State<CreatePaymentModal> {
  final _formKey = GlobalKey<FormState>();
  String _method = 'BANK_TRANSFER';
  late final TextEditingController _amountCtrl;
  late final TextEditingController _refCtrl;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(text: widget.invoice.payableAmount);
    _refCtrl = TextEditingController(
      text: 'ADM-${widget.invoice.id}-${DateTime.now().millisecondsSinceEpoch}',
    );
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _refCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await widget.apiClient.post(
        '/payments',
        body: {
          'reference': _refCtrl.text.trim(),
          'method': _method,
          'allocations': [
            {
              'invoiceId': widget.invoice.id,
              'amount': _amountCtrl.text.trim(),
            },
          ],
        },
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể tạo giao dịch.');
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
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Tạo giao dịch thu — ${widget.invoice.invoiceNumber}',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Có thể thu ngay: ${widget.invoice.payableAmount} đ',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 14),
                if (_error != null) ...[
                  Text(_error!,
                      style: const TextStyle(
                          color: Color(0xFFB91C1C), fontSize: 12)),
                  const SizedBox(height: 10),
                ],
                DropdownButtonFormField<String>(
                  initialValue: _method,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Phương thức thanh toán *',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'BANK_TRANSFER',
                      child: Text('Chuyển khoản (BANK_TRANSFER)'),
                    ),
                    DropdownMenuItem(
                      value: 'CASH',
                      child: Text('Tiền mặt (CASH)'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _method = v);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _amountCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Số tiền (VNĐ) *',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    final n = int.tryParse(v?.trim() ?? '');
                    if (n == null || n <= 0) return 'Nhập số tiền nguyên dương.';
                    final maxPayable =
                        int.tryParse(widget.invoice.payableAmount) ?? 0;
                    if (n > maxPayable) {
                      return 'Số tiền vượt mức còn có thể thu ($maxPayable đ).';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _refCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Mã tham chiếu (reference) *',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    final val = v?.trim() ?? '';
                    if (!RegExp(r'^[A-Za-z0-9_-]{8,100}$').hasMatch(val)) {
                      return 'Từ 8–100 ký tự chữ, số, _, -.';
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
                        backgroundColor: const Color(0xFF263852),
                      ),
                      child: Text(_saving ? 'Đang tạo...' : 'Tạo giao dịch'),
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

class ConfirmPaymentModal extends StatefulWidget {
  final ApiClient apiClient;
  final PaymentRecord payment;

  const ConfirmPaymentModal({
    super.key,
    required this.apiClient,
    required this.payment,
  });

  @override
  State<ConfirmPaymentModal> createState() => _ConfirmPaymentModalState();
}

class _ConfirmPaymentModalState extends State<ConfirmPaymentModal> {
  final _formKey = GlobalKey<FormState>();
  final _refCtrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _refCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await widget.apiClient.post(
        '/payments/${widget.payment.id}/confirm',
        body: {'providerReference': _refCtrl.text.trim()},
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        switch (e.code) {
          case 'PROVIDER_REFERENCE_USED':
            _error = 'Mã giao dịch / phiếu thu này đã được dùng cho giao dịch khác.';
          case 'PAYMENT_ALREADY_CONFIRMED':
            _error = 'Giao dịch này đã được xác nhận bằng mã khác trước đó.';
          case 'PAYMENT_EXPIRED':
            _error = 'Giao dịch chờ đã quá hạn 24 giờ.';
          case 'PAYMENT_NOT_PENDING':
            _error = 'Giao dịch không còn ở trạng thái PENDING.';
          default:
            _error = e.message;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể kết nối máy chủ.');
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
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Xác nhận đã nhận tiền — GD #${widget.payment.id}',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Số tiền: ${widget.payment.amount} đ (${widget.payment.method})',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 14),
                if (_error != null) ...[
                  Text(_error!,
                      style: const TextStyle(
                          color: Color(0xFFB91C1C), fontSize: 12)),
                  const SizedBox(height: 10),
                ],
                TextFormField(
                  controller: _refCtrl,
                  decoration: InputDecoration(
                    labelText: widget.payment.method == 'CASH'
                        ? 'Số phiếu thu tiền mặt (providerReference) *'
                        : 'Mã giao dịch ngân hàng (providerReference) *',
                    hintText: 'VD: VCB-20261209-001',
                    border: const OutlineInputBorder(),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Nhập mã đối soát / số phiếu thu.'
                      : null,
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
                        backgroundColor: const Color(0xFF15803D),
                      ),
                      child: Text(_saving ? 'Đang xác nhận...' : 'Xác nhận thu'),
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

class RejectPaymentModal extends StatefulWidget {
  final ApiClient apiClient;
  final PaymentRecord payment;

  const RejectPaymentModal({
    super.key,
    required this.apiClient,
    required this.payment,
  });

  @override
  State<RejectPaymentModal> createState() => _RejectPaymentModalState();
}

class _RejectPaymentModalState extends State<RejectPaymentModal> {
  final _formKey = GlobalKey<FormState>();
  final _reasonCtrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await widget.apiClient.post(
        '/payments/${widget.payment.id}/reject',
        body: {'reason': _reasonCtrl.text.trim()},
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể kết nối máy chủ.');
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
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Từ chối giao dịch #${widget.payment.id}',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Giao dịch sẽ chuyển sang FAILED và giải phóng số tiền đang giữ.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 14),
                if (_error != null) ...[
                  Text(_error!,
                      style: const TextStyle(
                          color: Color(0xFFB91C1C), fontSize: 12)),
                  const SizedBox(height: 10),
                ],
                TextFormField(
                  controller: _reasonCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Lý do từ chối *',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    final val = v?.trim() ?? '';
                    if (val.isEmpty || val.length > 500) {
                      return 'Nhập lý do (1–500 ký tự).';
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
                      child: Text(_saving ? 'Đang từ chối...' : 'Từ chối'),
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

class CreateMultiPaymentModal extends StatefulWidget {
  final ApiClient apiClient;
  final List<InvoiceSummary> payableInvoices;

  const CreateMultiPaymentModal({
    super.key,
    required this.apiClient,
    required this.payableInvoices,
  });

  @override
  State<CreateMultiPaymentModal> createState() =>
      _CreateMultiPaymentModalState();
}

class _CreateMultiPaymentModalState extends State<CreateMultiPaymentModal> {
  final _formKey = GlobalKey<FormState>();
  String _method = 'BANK_TRANSFER';
  late final TextEditingController _refCtrl;
  final Set<String> _selectedIds = {};
  final Map<String, TextEditingController> _amountCtrls = {};

  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refCtrl = TextEditingController(
      text: 'ADM-MULTI-${DateTime.now().millisecondsSinceEpoch}',
    );
    for (final inv in widget.payableInvoices) {
      _amountCtrls[inv.id] = TextEditingController(text: inv.payableAmount);
    }
  }

  @override
  void dispose() {
    _refCtrl.dispose();
    for (final c in _amountCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  int get _totalSelectedAmount {
    var sum = 0;
    for (final id in _selectedIds) {
      final val = int.tryParse(_amountCtrls[id]?.text.trim() ?? '') ?? 0;
      if (val > 0) sum += val;
    }
    return sum;
  }

  Future<void> _submit() async {
    if (_selectedIds.isEmpty) {
      setState(() => _error = 'Vui lòng chọn ít nhất 1 hóa đơn để thanh toán.');
      return;
    }
    if (_selectedIds.length > 50) {
      setState(() => _error = 'Mỗi giao dịch tối đa 50 hóa đơn.');
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    final allocations = <Map<String, dynamic>>[];
    for (final inv in widget.payableInvoices) {
      if (!_selectedIds.contains(inv.id)) continue;
      final amtText = _amountCtrls[inv.id]?.text.trim() ?? '';
      final amt = int.tryParse(amtText);
      final maxPayable = int.tryParse(inv.payableAmount) ?? 0;
      if (amt == null || amt <= 0) {
        setState(
          () => _error =
              'Số tiền phân bổ cho ${inv.invoiceNumber} phải là số nguyên dương.',
        );
        return;
      }
      if (amt > maxPayable) {
        setState(
          () => _error =
              'Số tiền cho ${inv.invoiceNumber} vượt mức còn có thể thu ($maxPayable đ).',
        );
        return;
      }
      allocations.add({'invoiceId': inv.id, 'amount': amtText});
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await widget.apiClient.post(
        '/payments',
        body: {
          'reference': _refCtrl.text.trim(),
          'method': _method,
          'allocations': allocations,
        },
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        if (e.code == 'PAYMENT_REFERENCE_USED') {
          _error = 'Mã tham chiếu này đã được sử dụng cho giao dịch khác.';
        } else if (e.code == 'ALLOCATION_REJECTED') {
          final fieldHint = e.fields.isNotEmpty
              ? e.fields.map((f) => '${f.field}: ${f.reason}').join('; ')
              : e.message;
          _error = 'Khoản phân bổ bị từ chối ($fieldHint).';
        } else {
          _error = e.message;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể tạo giao dịch gộp.');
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
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Thanh toán nhiều hóa đơn / Thanh toán một phần',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Chọn 1 hoặc nhiều hóa đơn còn khả năng thu và chỉnh số tiền phân bổ cho từng hóa đơn.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 14),
                if (_error != null) ...[
                  Container(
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
                  const SizedBox(height: 12),
                ],
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _method,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Phương thức thanh toán *',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'BANK_TRANSFER',
                            child: Text('Chuyển khoản (BANK_TRANSFER)'),
                          ),
                          DropdownMenuItem(
                            value: 'CASH',
                            child: Text('Tiền mặt (CASH)'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _method = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _refCtrl,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Mã tham chiếu (reference) *',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final val = v?.trim() ?? '';
                          if (!RegExp(r'^[A-Za-z0-9_-]{8,100}$')
                              .hasMatch(val)) {
                            return 'Từ 8–100 ký tự chữ, số, _, -.';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Flexible(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFCBD5E1)),
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: widget.payableInvoices.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: Color(0xFFE2E8F0)),
                      itemBuilder: (context, idx) {
                        final inv = widget.payableInvoices[idx];
                        final checked = _selectedIds.contains(inv.id);
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          child: Row(
                            children: [
                              Checkbox(
                                value: checked,
                                onChanged: (v) {
                                  setState(() {
                                    if (v == true) {
                                      _selectedIds.add(inv.id);
                                    } else {
                                      _selectedIds.remove(inv.id);
                                    }
                                  });
                                },
                              ),
                              Expanded(
                                flex: 3,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${inv.invoiceNumber} (Căn ${inv.apartmentNumber ?? '-'})',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                    Text(
                                      'Kỳ ${inv.period} · Có thể thu ngay: ${inv.payableAmount} đ',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(
                                width: 170,
                                child: TextField(
                                  controller: _amountCtrls[inv.id],
                                  enabled: checked,
                                  onChanged: (_) => setState(() {}),
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    labelText: 'Số tiền trả (đ)',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Text(
                      'Đã chọn ${_selectedIds.length} hóa đơn · Tổng thu: $_totalSelectedAmount đ',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Color(0xFF1E3A5F),
                      ),
                    ),
                    Wrap(
                      spacing: 10,
                      children: [
                        OutlinedButton(
                          onPressed: _saving
                              ? null
                              : () => Navigator.of(context).pop(false),
                          child: const Text('Hủy'),
                        ),
                        FilledButton(
                          onPressed: _saving ? null : _submit,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF263852),
                          ),
                          child: Text(
                            _saving ? 'Đang tạo...' : 'Tạo giao dịch gộp',
                          ),
                        ),
                      ],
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
