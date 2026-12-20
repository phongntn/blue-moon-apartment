import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import 'billing_badges.dart';
import 'billing_models.dart';
import 'payment_detail_screen.dart';

class InvoiceDetailScreen extends StatefulWidget {
  final ApiClient apiClient;
  final String invoiceId;
  final String? invoiceNumber;

  const InvoiceDetailScreen({
    super.key,
    required this.apiClient,
    required this.invoiceId,
    this.invoiceNumber,
  });

  @override
  State<InvoiceDetailScreen> createState() => _InvoiceDetailScreenState();
}

class _InvoiceDetailScreenState extends State<InvoiceDetailScreen> {
  InvoiceDetail? _detail;
  bool _loading = true;
  bool _notAvailable = false;
  bool _changed = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _loading = true;
      _error = null;
      _notAvailable = false;
    });

    try {
      final res = await widget.apiClient.get('/invoices/${widget.invoiceId}');
      final detail = InvoiceDetail.fromJson(res['data'] as Map<String, dynamic>);
      if (!mounted) return;
      setState(() => _detail = detail);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 404 || e.statusCode == 403) {
        setState(() {
          _notAvailable = true;
          _error = 'Hóa đơn không tồn tại hoặc bạn không còn quyền xem.';
        });
      } else {
        setState(() => _error = e.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không thể tải chi tiết hóa đơn.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openCreatePaymentSheet(InvoiceDetail invoice) async {
    final created = await showModalBottomSheet<PaymentItem>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _CreatePaymentSheet(
        apiClient: widget.apiClient,
        invoice: invoice,
      ),
    );
    if (created == null || !mounted) return;

    _changed = true;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PaymentDetailScreen(
          apiClient: widget.apiClient,
          paymentId: created.id,
          initialPayment: created,
        ),
      ),
    );
    if (mounted) {
      _loadDetail();
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.of(context).pop(_changed);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          title: Text(
            widget.invoiceNumber != null
                ? 'Hóa đơn ${widget.invoiceNumber}'
                : 'Chi tiết hóa đơn',
          ),
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF1E293B),
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(_changed),
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? _buildErrorView()
                : detail == null
                    ? const SizedBox.shrink()
                    : Column(
                        children: [
                          Expanded(
                            child: RefreshIndicator(
                              onRefresh: _loadDetail,
                              child: ListView(
                                padding:
                                    const EdgeInsets.fromLTRB(20, 12, 20, 24),
                                children: [
                                  _buildHeaderCard(detail),
                                  const SizedBox(height: 14),
                                  _buildAmountSummaryCard(detail),
                                  const SizedBox(height: 18),
                                  const Text(
                                    'Chi tiết các khoản phí',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1E293B),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  if (detail.lines.isEmpty)
                                    const Text(
                                      'Chưa có dòng phí nào.',
                                      style:
                                          TextStyle(color: Color(0xFF64748B)),
                                    )
                                  else
                                    ...detail.lines.map(_buildLineCard),
                                ],
                              ),
                            ),
                          ),
                          if (detail.canPay)
                            SafeArea(
                              top: false,
                              child: Container(
                                padding:
                                    const EdgeInsets.fromLTRB(20, 12, 20, 16),
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  border: Border(
                                    top: BorderSide(color: Color(0xFFE2E8F0)),
                                  ),
                                ),
                                child: SizedBox(
                                  width: double.infinity,
                                  height: 48,
                                  child: FilledButton.icon(
                                    onPressed: () =>
                                        _openCreatePaymentSheet(detail),
                                    icon: const Icon(Icons.payments_outlined),
                                    label: Text(
                                      'Thanh toán ${formatVnd(detail.payableAmount)}',
                                    ),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: const Color(0xFF263852),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
      ),
    );
  }

  Widget _buildHeaderCard(InvoiceDetail d) {
    final style = invoiceStatusStyle(d.status, d.paymentStatus);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              BillingStatusBadge(style: style),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  formatPeriodLabel(d.period),
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF263852),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            d.invoiceNumber,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${d.apartmentNumber != null ? 'Căn hộ ${d.apartmentNumber} · ' : ''}'
            'Hạn thanh toán: ${formatDateOnly(d.dueDate)}',
            style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
          ),
          if (d.issuedAt != null) ...[
            const SizedBox(height: 4),
            Text(
              'Phát hành: ${formatBillingDateTime(d.issuedAt!)}'
              '${d.issuedBy != null ? ' · ${d.issuedBy!.displayName}' : ''}',
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAmountSummaryCard(InvoiceDetail d) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          _AmountRow(label: 'Tổng tiền hóa đơn', amount: d.totalAmount),
          const SizedBox(height: 8),
          _AmountRow(
            label: 'Đã thanh toán',
            amount: d.paidAmount,
            valueColor: const Color(0xFF047857),
          ),
          const SizedBox(height: 8),
          _AmountRow(label: 'Công nợ còn lại', amount: d.outstandingAmount),
          if (d.pendingAmount > 0) ...[
            const SizedBox(height: 8),
            _AmountRow(
              label: 'Chờ xác nhận',
              amount: d.pendingAmount,
              valueColor: const Color(0xFF1D4ED8),
            ),
            const SizedBox(height: 4),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Khoản chờ xác nhận vẫn nằm trong công nợ.',
                style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1),
          ),
          _AmountRow(
            label: 'Có thể thanh toán ngay',
            amount: d.payableAmount,
            bold: true,
            valueColor: d.payableAmount > 0
                ? const Color(0xFFB91C1C)
                : const Color(0xFF047857),
          ),
        ],
      ),
    );
  }

  Widget _buildLineCard(InvoiceLine line) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: const Color(0xFFF8FAFC),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    line.feeName,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  formatVnd(line.amount),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF263852),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              line.description,
              style: const TextStyle(
                fontSize: 12,
                height: 1.4,
                color: Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'SL: ${formatDecimalDisplay(line.quantity)} ${line.unit} × '
              '${formatVnd(parseWholeMoney(line.unitPrice))}/${line.unit}',
              style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _notAvailable ? Icons.lock_outline : Icons.error_outline,
              size: 48,
              color: const Color(0xFFDC2626),
            ),
            const SizedBox(height: 12),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _notAvailable
                  ? () => Navigator.of(context).pop(_changed)
                  : _loadDetail,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF263852),
              ),
              child: Text(_notAvailable ? 'Quay lại' : 'Thử lại'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AmountRow extends StatelessWidget {
  final String label;
  final int amount;
  final bool bold;
  final Color? valueColor;

  const _AmountRow({
    required this.label,
    required this.amount,
    this.bold = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: bold ? 14 : 13,
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
              color: bold ? const Color(0xFF1E293B) : const Color(0xFF475569),
            ),
          ),
        ),
        Text(
          formatVnd(amount),
          style: TextStyle(
            fontSize: bold ? 16 : 13,
            fontWeight: bold ? FontWeight.bold : FontWeight.w600,
            color: valueColor ?? const Color(0xFF1E293B),
          ),
        ),
      ],
    );
  }
}

class _CreatePaymentSheet extends StatefulWidget {
  final ApiClient apiClient;
  final InvoiceDetail invoice;

  const _CreatePaymentSheet({
    required this.apiClient,
    required this.invoice,
  });

  @override
  State<_CreatePaymentSheet> createState() => _CreatePaymentSheetState();
}

class _CreatePaymentSheetState extends State<_CreatePaymentSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountCtrl;
  late final String _reference;

  String _method = 'BANK_TRANSFER';
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController(
      text: widget.invoice.payableAmount.toString(),
    );
    _reference = generatePaymentReference(widget.invoice.id);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final amount = int.tryParse(_amountCtrl.text.trim()) ?? 0;
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final res = await widget.apiClient.post(
        '/payments',
        body: {
          'reference': _reference,
          'method': _method,
          'allocations': [
            {
              'invoiceId': widget.invoice.id,
              'amount': amount.toString(),
            },
          ],
        },
      );
      final payment = PaymentItem.fromJson(res['data'] as Map<String, dynamic>);
      if (!mounted) return;
      Navigator.of(context).pop(payment);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Không thể tạo yêu cầu thanh toán. Vui lòng thử lại.';
        });
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final maxPayable = widget.invoice.payableAmount;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 24 + bottomInset),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFF94A3B8),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Tạo yêu cầu thanh toán',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                '${widget.invoice.invoiceNumber} · Tối đa ${formatVnd(maxPayable)}',
                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 16),
              if (_error != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFFECACA)),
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
              const Text(
                'Phương thức thanh toán',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1E293B),
                ),
              ),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'BANK_TRANSFER',
                    icon: Icon(Icons.account_balance_outlined),
                    label: Text('Chuyển khoản'),
                  ),
                  ButtonSegment(
                    value: 'CASH',
                    icon: Icon(Icons.payments_outlined),
                    label: Text('Tiền mặt'),
                  ),
                ],
                selected: {_method},
                onSelectionChanged: _submitting
                    ? null
                    : (s) => setState(() => _method = s.first),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: 'Số tiền thanh toán (VND) *',
                  helperText: 'Hỗ trợ thanh toán toàn bộ hoặc một phần.',
                  border: const OutlineInputBorder(),
                  suffixText: 'VND',
                  suffixIcon: TextButton(
                    onPressed: _submitting
                        ? null
                        : () => _amountCtrl.text = maxPayable.toString(),
                    child: const Text('Tất cả'),
                  ),
                ),
                validator: (value) {
                  final parsed = int.tryParse((value ?? '').trim());
                  if (parsed == null || parsed <= 0) {
                    return 'Vui lòng nhập số tiền hợp lệ lớn hơn 0.';
                  }
                  if (parsed > maxPayable) {
                    return 'Số tiền vượt quá mức còn phải trả (${formatVnd(maxPayable)}).';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: Text(
                  'Mã tham chiếu giao dịch: $_reference\n'
                  'Sau khi gửi yêu cầu, số tiền sẽ được tạm giữ 24 giờ để Ban quản lý xác nhận.',
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.45,
                    color: Color(0xFF475569),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _submitting
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: const Text('Hủy'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _submitting ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF263852),
                      ),
                      child: Text(
                        _submitting ? 'Đang gửi...' : 'Xác nhận tạo',
                      ),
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
