import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import '../../core/widgets/segmented_tab_bar.dart';
import 'billing_badges.dart';
import 'billing_models.dart';
import 'invoice_detail_screen.dart';
import 'payment_detail_screen.dart';

enum _InvoiceFilter { all, payable, paid }

enum _PaymentFilter { all, pending, succeeded, closed }

class BillingTab extends StatefulWidget {
  final ApiClient apiClient;

  const BillingTab({super.key, required this.apiClient});

  @override
  State<BillingTab> createState() => _BillingTabState();
}

class _BillingTabState extends State<BillingTab> {
  int _sectionIndex = 0;
  bool _loading = true;
  String? _error;

  List<InvoiceSummary> _invoices = const [];
  List<PaymentItem> _payments = const [];
  _InvoiceFilter _invoiceFilter = _InvoiceFilter.all;
  _PaymentFilter _paymentFilter = _PaymentFilter.all;

  bool _batchMode = false;
  final Set<String> _selectedInvoiceIds = <String>{};
  bool _submittingBatch = false;

  @override
  void initState() {
    super.initState();
    _fetchAll();
  }

  Future<void> _fetchAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final results = await Future.wait([
        widget.apiClient.get('/invoices'),
        widget.apiClient.get('/payments'),
      ]);

      final rawInvoices = (results[0]['data'] as List<dynamic>?) ?? const [];
      final rawPayments = (results[1]['data'] as List<dynamic>?) ?? const [];

      if (!mounted) return;
      setState(() {
        _invoices = rawInvoices
            .map((e) => InvoiceSummary.fromJson(e as Map<String, dynamic>))
            .toList();
        _payments = rawPayments
            .map((e) => PaymentItem.fromJson(e as Map<String, dynamic>))
            .toList();
        _selectedInvoiceIds.removeWhere(
          (id) => !_invoices.any((inv) => inv.id == id && inv.canPay),
        );
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Không thể tải dữ liệu hóa đơn và thanh toán.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openInvoice(InvoiceSummary invoice) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => InvoiceDetailScreen(
          apiClient: widget.apiClient,
          invoiceId: invoice.id,
          invoiceNumber: invoice.invoiceNumber,
        ),
      ),
    );
    if (changed == true && mounted) {
      _fetchAll();
    }
  }

  Future<void> _openPayment(PaymentItem payment) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PaymentDetailScreen(
          apiClient: widget.apiClient,
          paymentId: payment.id,
          initialPayment: payment,
        ),
      ),
    );
    if (changed == true && mounted) {
      _fetchAll();
    }
  }

  void _toggleInvoiceSelection(InvoiceSummary inv) {
    if (!inv.canPay) return;
    setState(() {
      if (_selectedInvoiceIds.contains(inv.id)) {
        _selectedInvoiceIds.remove(inv.id);
      } else {
        if (_selectedInvoiceIds.length >= 50) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Chỉ có thể thanh toán gộp tối đa 50 hóa đơn/lần.'),
            ),
          );
          return;
        }
        _selectedInvoiceIds.add(inv.id);
      }
    });
  }

  Future<void> _submitBatchPayment() async {
    final selectedInvoices = _invoices
        .where((inv) => _selectedInvoiceIds.contains(inv.id) && inv.canPay)
        .toList();
    if (selectedInvoices.isEmpty) return;

    final method = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Thanh toán gộp ${selectedInvoices.length} hóa đơn',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Tổng số tiền: ${formatVnd(selectedInvoices.fold(0, (s, i) => s + i.payableAmount))}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFB91C1C),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => Navigator.of(ctx).pop('BANK_TRANSFER'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF263852),
                  minimumSize: const Size.fromHeight(46),
                ),
                icon: const Icon(Icons.account_balance_outlined),
                label: const Text('Chuyển khoản ngân hàng'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(ctx).pop('CASH'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                ),
                icon: const Icon(Icons.payments_outlined),
                label: const Text('Tiền mặt tại văn phòng BQL'),
              ),
            ],
          ),
        ),
      ),
    );

    if (method == null || !mounted) return;

    setState(() => _submittingBatch = true);
    try {
      final res = await widget.apiClient.post(
        '/payments',
        body: {
          'reference': generatePaymentReference(
            'BATCH_${selectedInvoices.length}',
          ),
          'method': method,
          'allocations': selectedInvoices
              .map(
                (inv) => {
                  'invoiceId': inv.id,
                  'amount': inv.payableAmount.toString(),
                },
              )
              .toList(),
        },
      );

      final data = res['data'] as Map<String, dynamic>;
      final createdPayment = PaymentItem.fromJson(data);

      if (!mounted) return;
      setState(() {
        _batchMode = false;
        _selectedInvoiceIds.clear();
      });

      await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => PaymentDetailScreen(
            apiClient: widget.apiClient,
            paymentId: createdPayment.id,
            initialPayment: createdPayment,
          ),
        ),
      );

      if (mounted) _fetchAll();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.detailedMessage),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không thể tạo giao dịch thanh toán gộp.'),
            backgroundColor: Color(0xFFDC2626),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submittingBatch = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalOutstanding = _invoices.fold<int>(
      0,
      (sum, inv) => sum + inv.outstandingAmount,
    );
    final totalPayable = _invoices.fold<int>(
      0,
      (sum, inv) => sum + inv.payableAmount,
    );
    final totalPending = _invoices.fold<int>(
      0,
      (sum, inv) => sum + inv.pendingAmount,
    );
    final payableInvoices = _invoices.where((i) => i.canPay).toList();
    final selectedTotal = _invoices
        .where((i) => _selectedInvoiceIds.contains(i.id))
        .fold<int>(0, (s, i) => s + i.payableAmount);

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _fetchAll,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Hóa đơn & Thanh toán',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Theo dõi công nợ và lịch sử giao dịch căn hộ',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_sectionIndex == 0 && payableInvoices.length > 1)
                      TextButton.icon(
                        onPressed: () {
                          setState(() {
                            _batchMode = !_batchMode;
                            if (!_batchMode) _selectedInvoiceIds.clear();
                          });
                        },
                        icon: Icon(
                          _batchMode
                              ? Icons.close
                              : Icons.checklist_rtl_outlined,
                          size: 18,
                        ),
                        label: Text(_batchMode ? 'Hủy chọn' : 'Thanh toán gộp'),
                      ),
                    IconButton(
                      tooltip: 'Làm mới',
                      onPressed: _loading ? null : _fetchAll,
                      icon: const Icon(Icons.refresh, color: Color(0xFF263852)),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _buildSummaryCard(totalOutstanding, totalPending, totalPayable),
                const SizedBox(height: 14),
                _buildSectionSwitcher(),
                const SizedBox(height: 12),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_error != null)
                  _buildErrorCard()
                else if (_sectionIndex == 0)
                  ..._buildInvoicesSection()
                else
                  ..._buildPaymentsSection(),
              ],
            ),
          ),
        ),
        if (_sectionIndex == 0 && _batchMode && _selectedInvoiceIds.isNotEmpty)
          Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Color(0xFFCBD5E1))),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Đã chọn ${_selectedInvoiceIds.length} hóa đơn',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      Text(
                        formatVnd(selectedTotal),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFB91C1C),
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  onPressed: _submittingBatch ? null : _submitBatchPayment,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF263852),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                  ),
                  child: Text(
                    _submittingBatch ? 'Đang tạo...' : 'Thanh toán ngay',
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildSummaryCard(
    int totalOutstanding,
    int totalPending,
    int totalPayable,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF263852),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Công nợ còn lại',
            style: TextStyle(fontSize: 12, color: Color(0xFFCBD5E1)),
          ),
          const SizedBox(height: 6),
          Text(
            formatVnd(totalOutstanding),
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          if (totalPending > 0) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Chờ xác nhận: ${formatVnd(totalPending)}',
                style: const TextStyle(fontSize: 12, color: Colors.white),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'Có thể thanh toán ngay: ${formatVnd(totalPayable)}',
            style: const TextStyle(fontSize: 12, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionSwitcher() {
    final pendingPaymentsCount = _payments.where((p) => p.isPending).length;
    return SegmentedTabBar(
      labels: [
        'Hóa đơn (${_invoices.length})',
        pendingPaymentsCount > 0
            ? 'Thanh toán (${_payments.length} · $pendingPaymentsCount chờ)'
            : 'Thanh toán (${_payments.length})',
      ],
      selectedIndex: _sectionIndex,
      onChanged: (index) => setState(() {
        _sectionIndex = index;
        if (index != 0) {
          _batchMode = false;
          _selectedInvoiceIds.clear();
        }
      }),
    );
  }

  List<Widget> _buildInvoicesSection() {
    final filtered = _invoices.where((inv) {
      switch (_invoiceFilter) {
        case _InvoiceFilter.all:
          return true;
        case _InvoiceFilter.payable:
          return inv.canPay || inv.pendingAmount > 0;
        case _InvoiceFilter.paid:
          return inv.isSettled;
      }
    }).toList();

    return [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            ChoiceChip(
              label: Text('Tất cả (${_invoices.length})'),
              selected: _invoiceFilter == _InvoiceFilter.all,
              onSelected: (_) =>
                  setState(() => _invoiceFilter = _InvoiceFilter.all),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: Text(
                'Chưa xong (${_invoices.where((i) => i.canPay || i.pendingAmount > 0).length})',
              ),
              selected: _invoiceFilter == _InvoiceFilter.payable,
              onSelected: (_) =>
                  setState(() => _invoiceFilter = _InvoiceFilter.payable),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: Text(
                'Đã thanh toán (${_invoices.where((i) => i.isSettled).length})',
              ),
              selected: _invoiceFilter == _InvoiceFilter.paid,
              onSelected: (_) =>
                  setState(() => _invoiceFilter = _InvoiceFilter.paid),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (filtered.isEmpty)
        _buildEmptyCard(
          icon: Icons.receipt_long_outlined,
          title: 'Không có hóa đơn phù hợp',
          subtitle: _invoices.isEmpty
              ? 'Các hóa đơn phát hành cho căn hộ của bạn sẽ hiển thị tại đây.'
              : 'Thử chuyển sang bộ lọc khác để xem đầy đủ hóa đơn.',
        )
      else
        ...filtered.map(_buildInvoiceCard),
    ];
  }

  Widget _buildInvoiceCard(InvoiceSummary inv) {
    final style = invoiceStatusStyle(inv.status, inv.paymentStatus);
    final isSelected = _selectedInvoiceIds.contains(inv.id);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: isSelected ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isSelected ? const Color(0xFF263852) : const Color(0xFFCBD5E1),
          width: isSelected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          if (_batchMode) {
            if (inv.canPay) {
              _toggleInvoiceSelection(inv);
            } else {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Hóa đơn này không ở trạng thái cần thanh toán.',
                  ),
                ),
              );
            }
          } else {
            _openInvoice(inv);
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              if (_batchMode) ...[
                Checkbox(
                  value: isSelected,
                  onChanged: inv.canPay
                      ? (_) => _toggleInvoiceSelection(inv)
                      : null,
                ),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            inv.invoiceNumber,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                        ),
                        BillingStatusBadge(style: style),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${inv.apartmentNumber != null ? 'Căn ${inv.apartmentNumber} · ' : ''}'
                      '${formatPeriodLabel(inv.period)} · Hạn ${formatDateOnly(inv.dueDate)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Tổng: ${formatVnd(inv.totalAmount)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF475569),
                                ),
                              ),
                              if (inv.outstandingAmount > 0) ...[
                                Text(
                                  'Công nợ còn lại: ${formatVnd(inv.outstandingAmount)}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFFB91C1C),
                                  ),
                                ),
                                Text(
                                  'Có thể thanh toán ngay: ${formatVnd(inv.payableAmount)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                              ],
                              if (inv.pendingAmount > 0)
                                Text(
                                  'Chờ xác nhận: ${formatVnd(inv.pendingAmount)}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF1D4ED8),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (!_batchMode)
                          const Icon(
                            Icons.chevron_right,
                            color: Color(0xFF64748B),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildPaymentsSection() {
    final filtered = _payments.where((p) {
      switch (_paymentFilter) {
        case _PaymentFilter.all:
          return true;
        case _PaymentFilter.pending:
          return p.status == 'PENDING';
        case _PaymentFilter.succeeded:
          return p.status == 'SUCCEEDED';
        case _PaymentFilter.closed:
          return p.status == 'FAILED' ||
              p.status == 'CANCELLED' ||
              p.status == 'EXPIRED';
      }
    }).toList();

    return [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            ChoiceChip(
              label: Text('Tất cả (${_payments.length})'),
              selected: _paymentFilter == _PaymentFilter.all,
              onSelected: (_) =>
                  setState(() => _paymentFilter = _PaymentFilter.all),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: const Text('Chờ xác nhận'),
              selected: _paymentFilter == _PaymentFilter.pending,
              onSelected: (_) =>
                  setState(() => _paymentFilter = _PaymentFilter.pending),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: const Text('Thành công'),
              selected: _paymentFilter == _PaymentFilter.succeeded,
              onSelected: (_) =>
                  setState(() => _paymentFilter = _PaymentFilter.succeeded),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: const Text('Hủy / Từ chối'),
              selected: _paymentFilter == _PaymentFilter.closed,
              onSelected: (_) =>
                  setState(() => _paymentFilter = _PaymentFilter.closed),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (filtered.isEmpty)
        _buildEmptyCard(
          icon: Icons.payments_outlined,
          title: 'Chưa có giao dịch thanh toán',
          subtitle:
              'Các yêu cầu thanh toán hóa đơn của bạn sẽ được lưu lịch sử tại đây.',
        )
      else
        ...filtered.map(_buildPaymentCard),
    ];
  }

  Widget _buildPaymentCard(PaymentItem p) {
    final style = paymentStatusStyle(p.status);
    final invoiceLabels = p.allocations.map((a) => a.invoiceNumber).join(', ');
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: const Color(0xFFF8FAFC),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openPayment(p),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      formatVnd(p.amount),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                  ),
                  BillingStatusBadge(style: style),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${paymentMethodLabel(p.method)} · ${formatBillingDateTime(p.initiatedAt)}',
                style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
              ),
              if (invoiceLabels.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Hóa đơn: $invoiceLabels',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                'Mã: ${p.reference}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyCard({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: const BoxDecoration(
              color: Color(0xFFE2E8F0),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 26, color: const Color(0xFF64748B)),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFDC2626)),
      ),
      child: Column(
        children: [
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 13),
          ),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: _fetchAll, child: const Text('Thử lại')),
        ],
      ),
    );
  }
}
