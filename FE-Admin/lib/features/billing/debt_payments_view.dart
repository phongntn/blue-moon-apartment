import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import 'billing_modals.dart';
import 'billing_models.dart';

class DebtPaymentsView extends StatefulWidget {
  final ApiClient apiClient;
  const DebtPaymentsView({super.key, required this.apiClient});

  @override
  State<DebtPaymentsView> createState() => _DebtPaymentsViewState();
}

class _DebtPaymentsViewState extends State<DebtPaymentsView> {
  bool _showDebtInvoicesTab = false;
  bool _loading = true;
  bool _cancelling = false;
  String? _error;

  String? _filterPaymentStatus;
  List<PaymentRecord> _payments = const [];
  List<InvoiceSummary> _invoices = const [];

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final paymentQuery = _filterPaymentStatus == null
        ? ''
        : '?status=$_filterPaymentStatus';

    try {
      final results = await Future.wait([
        widget.apiClient.get('/payments$paymentQuery'),
        widget.apiClient.get('/invoices?status=ISSUED'),
      ]);

      final rawPayments = (results[0]['data'] as List<dynamic>?) ?? const [];
      final rawInvoices = (results[1]['data'] as List<dynamic>?) ?? const [];

      if (!mounted) return;
      setState(() {
        _payments = rawPayments
            .map((e) => PaymentRecord.fromJson(e as Map<String, dynamic>))
            .toList();
        _invoices = rawInvoices
            .map((e) => InvoiceSummary.fromJson(e as Map<String, dynamic>))
            .toList();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể tải dữ liệu công nợ.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openConfirmModal(PaymentRecord p) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ConfirmPaymentModal(
        apiClient: widget.apiClient,
        payment: p,
      ),
    );
    if (confirmed == true && mounted) _loadAll();
  }

  Future<void> _openRejectModal(PaymentRecord p) async {
    final rejected = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => RejectPaymentModal(
        apiClient: widget.apiClient,
        payment: p,
      ),
    );
    if (rejected == true && mounted) _loadAll();
  }

  Future<void> _cancelPayment(PaymentRecord p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hủy giao dịch #${p.id}?'),
        content: const Text(
          'Giao dịch sẽ chuyển sang CANCELLED và giải phóng số tiền đang giữ.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Đóng'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xác nhận hủy'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || _cancelling) return;

    setState(() => _cancelling = true);
    try {
      await widget.apiClient.post('/payments/${p.id}/cancel', body: {});
      if (mounted) await _loadAll();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không thể hủy giao dịch. Vui lòng thử lại.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  Future<void> _openMultiPaymentModal(List<InvoiceSummary> payableInvoices) async {
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CreateMultiPaymentModal(
        apiClient: widget.apiClient,
        payableInvoices: payableInvoices,
      ),
    );
    if (created == true && mounted) _loadAll();
  }

  Future<void> _sendReminder(InvoiceSummary inv) async {
    try {
      final res = await widget.apiClient.post(
        '/invoices/${inv.id}/payment-due-reminder',
        body: {},
      );
      if (!mounted) return;
      final data = (res['data'] as Map<String, dynamic>?) ?? const {};
      final outcome = (data['outcome'] as String?) ?? '';
      final alertId = data['alertId']?.toString();
      final msg = switch (outcome) {
        'DELIVERED' =>
          'Đã gửi nhắc hạn cho ${inv.invoiceNumber} (Alert #${alertId ?? '-'}).',
        'UNCHANGED' =>
          'Hóa đơn ${inv.invoiceNumber} đã có nhắc hạn trước đó cho chủ căn hiện tại.',
        'NOT_ELIGIBLE' =>
          'Hóa đơn ${inv.invoiceNumber} chưa đến hạn hoặc đã hết dư nợ.',
        'NO_CURRENT_OWNER' =>
          'Căn hộ của ${inv.invoiceNumber} chưa có chủ sở hữu để nhận nhắc hạn.',
        'ALERT_RESOLVED' => 'Nhắc hạn của ${inv.invoiceNumber} đã được đóng.',
        _ => 'Đã xử lý nhắc hạn cho ${inv.invoiceNumber} ($outcome).',
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không thể gửi nhắc hạn hóa đơn.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final unpaidInvoices = _invoices
        .where((i) => (int.tryParse(i.outstandingAmount) ?? 0) > 0)
        .toList();
    final payableInvoices = _invoices
        .where((i) => (int.tryParse(i.payableAmount) ?? 0) > 0)
        .toList();
    final totalOutstanding = unpaidInvoices.fold<int>(
      0,
      (sum, i) => sum + (int.tryParse(i.outstandingAmount) ?? 0),
    );
    final totalPending = _invoices.fold<int>(
      0,
      (sum, i) => sum + (int.tryParse(i.pendingAmount) ?? 0),
    );
    final totalPayable = payableInvoices.fold<int>(
      0,
      (sum, i) => sum + int.parse(i.payableAmount),
    );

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
                    'Theo dõi Công nợ & Thanh toán',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Khoản chờ xác nhận vẫn nằm trong công nợ. Có thể thu ngay là phần chưa bị giữ.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                ],
              ),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    label: Text('Giao dịch Thanh toán'),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text('Hóa đơn còn nợ'),
                  ),
                ],
                selected: {_showDebtInvoicesTab},
                onSelectionChanged: (s) =>
                    setState(() => _showDebtInvoicesTab = s.first),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Summary cards
          Row(
            children: [
              Expanded(
                child: _SummaryCard(
                  label: 'Hóa đơn còn công nợ',
                  value: '${unpaidInvoices.length} hóa đơn',
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _SummaryCard(
                  label: 'Công nợ còn lại',
                  value: '$totalOutstanding đ',
                  highlightColor: const Color(0xFFB91C1C),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _SummaryCard(
                  label: 'Chờ xác nhận',
                  value: '$totalPending đ',
                  highlightColor: const Color(0xFFD97706),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _SummaryCard(
                  label: 'Có thể thu ngay',
                  value: '$totalPayable đ',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          if (!_showDebtInvoicesTab) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: Wrap(
                spacing: 12,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 210,
                    child: DropdownButtonFormField<String?>(
                      initialValue: _filterPaymentStatus,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Trạng thái giao dịch',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: null, child: Text('Tất cả')),
                        DropdownMenuItem(
                            value: 'PENDING', child: Text('PENDING (Chờ xác nhận)')),
                        DropdownMenuItem(
                            value: 'SUCCEEDED', child: Text('SUCCEEDED')),
                        DropdownMenuItem(
                            value: 'FAILED', child: Text('FAILED')),
                        DropdownMenuItem(
                            value: 'CANCELLED', child: Text('CANCELLED')),
                        DropdownMenuItem(
                            value: 'EXPIRED', child: Text('EXPIRED')),
                      ],
                      onChanged: (v) {
                        setState(() => _filterPaymentStatus = v);
                        _loadAll();
                      },
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _loading ? null : _loadAll,
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('Làm mới'),
                  ),
                  FilledButton.icon(
                    onPressed: (_loading || payableInvoices.isEmpty)
                        ? null
                        : () => _openMultiPaymentModal(payableInvoices),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF263852),
                    ),
                    icon: const Icon(Icons.payments_outlined, size: 16),
                    label: const Text('Thanh toán nhiều hóa đơn'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!,
                                style:
                                    const TextStyle(color: Color(0xFFB91C1C))),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: _loadAll,
                              child: const Text('Thử lại'),
                            ),
                          ],
                        ),
                      )
                    : _showDebtInvoicesTab
                        ? _buildDebtInvoicesTable(unpaidInvoices)
                        : _buildPaymentsTable(),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentsTable() {
    if (_payments.isEmpty) {
      return const Center(
        child: Text(
          'Chưa có giao dịch thanh toán nào.',
          style: TextStyle(color: Color(0xFF64748B)),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: const BoxDecoration(
              color: Color(0xFFE2E8F0),
              borderRadius: BorderRadius.vertical(top: Radius.circular(9)),
            ),
            child: const Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Text('Mã GD / Ref',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('Phương thức',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('Hóa đơn',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('Số tiền',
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
          Expanded(
            child: ListView.separated(
              itemCount: _payments.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, color: Color(0xFFE2E8F0)),
              itemBuilder: (context, idx) {
                final p = _payments[idx];
                final invoicesLabel = p.allocations
                    .map((a) => '${a.invoiceNumber} (${a.amount}đ)')
                    .join(', ');
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: Text(
                          '#${p.id} · ${p.reference}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Expanded(flex: 2, child: Text(p.method)),
                      Expanded(
                        flex: 2,
                        child: Text(
                          invoicesLabel.isEmpty ? '-' : invoicesLabel,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      Expanded(flex: 2, child: Text('${p.amount} đ')),
                      Expanded(
                        flex: 2,
                        child: Text(
                          p.status,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: p.status == 'SUCCEEDED'
                                ? const Color(0xFF15803D)
                                : p.status == 'PENDING'
                                    ? const Color(0xFFD97706)
                                    : const Color(0xFFB91C1C),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: p.status == 'PENDING'
                            ? Wrap(
                                spacing: 4,
                                children: [
                                  TextButton(
                                    onPressed: _cancelling
                                        ? null
                                        : () => _openConfirmModal(p),
                                    style: TextButton.styleFrom(
                                      foregroundColor: const Color(0xFF15803D),
                                    ),
                                    child: const Text('Xác nhận'),
                                  ),
                                  TextButton(
                                    onPressed: _cancelling
                                        ? null
                                        : () => _openRejectModal(p),
                                    style: TextButton.styleFrom(
                                      foregroundColor: const Color(0xFFDC2626),
                                    ),
                                    child: const Text('Từ chối'),
                                  ),
                                  TextButton(
                                    onPressed: _cancelling
                                        ? null
                                        : () => _cancelPayment(p),
                                    child: const Text('Hủy'),
                                  ),
                                ],
                              )
                            : Text(
                                p.providerReference ?? p.failureReason ?? '-',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDebtInvoicesTable(List<InvoiceSummary> unpaid) {
    if (unpaid.isEmpty) {
      return const Center(
        child: Text(
          'Không có hóa đơn nào đang còn công nợ.',
          style: TextStyle(color: Color(0xFF15803D)),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: const BoxDecoration(
              color: Color(0xFFE2E8F0),
              borderRadius: BorderRadius.vertical(top: Radius.circular(9)),
            ),
            child: const Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Text('Số HĐ',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 1,
                  child: Text('Căn',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('Hạn TT',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('Công nợ còn lại',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('Chờ xác nhận',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('Có thể thu ngay',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('Thao tác',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              itemCount: unpaid.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, color: Color(0xFFE2E8F0)),
              itemBuilder: (context, idx) {
                final inv = unpaid[idx];
                final payable = int.tryParse(inv.payableAmount) ?? 0;
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: Text(
                          inv.invoiceNumber,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Expanded(
                        flex: 1,
                        child: Text(inv.apartmentNumber ?? '-'),
                      ),
                      Expanded(flex: 2, child: Text(inv.dueDate)),
                      Expanded(
                        flex: 2,
                        child: Text(
                          '${inv.outstandingAmount} đ',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFB91C1C),
                          ),
                        ),
                      ),
                      Expanded(flex: 2, child: Text('${inv.pendingAmount} đ')),
                      Expanded(flex: 2, child: Text('${inv.payableAmount} đ')),
                      Expanded(
                        flex: 2,
                        child: Wrap(
                          spacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (payable > 0)
                              TextButton(
                                onPressed: () async {
                                  final ok = await showDialog<bool>(
                                    context: context,
                                    barrierDismissible: false,
                                    builder: (_) => CreatePaymentModal(
                                      apiClient: widget.apiClient,
                                      invoice: inv,
                                    ),
                                  );
                                  if (ok == true && mounted) _loadAll();
                                },
                                child: const Text('Tạo phiếu thu'),
                              )
                            else
                              const Text('Chờ xác nhận'),
                            TextButton(
                              onPressed: () => _sendReminder(inv),
                              child: const Text('Nhắc hạn'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String label;
  final String value;
  final Color? highlightColor;

  const _SummaryCard({
    required this.label,
    required this.value,
    this.highlightColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: highlightColor ?? const Color(0xFF1E293B),
            ),
          ),
        ],
      ),
    );
  }
}
