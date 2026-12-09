import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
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

  @override
  Widget build(BuildContext context) {
    final totalPayable =
        _invoices.fold<int>(0, (sum, inv) => sum + inv.payableAmount);
    final totalPending =
        _invoices.fold<int>(0, (sum, inv) => sum + inv.pendingAmount);

    return RefreshIndicator(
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
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Làm mới',
                onPressed: _loading ? null : _fetchAll,
                icon: const Icon(Icons.refresh, color: Color(0xFF263852)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _buildSummaryCard(totalPayable, totalPending),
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
    );
  }

  Widget _buildSummaryCard(int totalPayable, int totalPending) {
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
            'Tổng số tiền cần thanh toán',
            style: TextStyle(fontSize: 12, color: Color(0xFFCBD5E1)),
          ),
          const SizedBox(height: 6),
          Text(
            formatVnd(totalPayable),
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
                'Đang chờ BQL xác nhận: ${formatVnd(totalPending)}',
                style: const TextStyle(fontSize: 12, color: Colors.white),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionSwitcher() {
    final pendingPaymentsCount = _payments.where((p) => p.isPending).length;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFE2E8F0),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SegmentButton(
              label: 'Hóa đơn (${_invoices.length})',
              active: _sectionIndex == 0,
              onTap: () => setState(() => _sectionIndex = 0),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _SegmentButton(
              label: pendingPaymentsCount > 0
                  ? 'Thanh toán (${_payments.length} · $pendingPaymentsCount chờ)'
                  : 'Thanh toán (${_payments.length})',
              active: _sectionIndex == 1,
              onTap: () => setState(() => _sectionIndex = 1),
            ),
          ),
        ],
      ),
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
        onTap: () => _openInvoice(inv),
        child: Padding(
          padding: const EdgeInsets.all(14),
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
                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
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
                        if (inv.payableAmount > 0)
                          Text(
                            'Cần trả: ${formatVnd(inv.payableAmount)}',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFB91C1C),
                            ),
                          )
                        else if (inv.pendingAmount > 0)
                          Text(
                            'Đang chờ xác nhận: ${formatVnd(inv.pendingAmount)}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF1D4ED8),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: Color(0xFF64748B)),
                ],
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
                  style:
                      const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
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
          OutlinedButton(
            onPressed: _fetchAll,
            child: const Text('Thử lại'),
          ),
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _SegmentButton({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            color: active ? const Color(0xFF1E293B) : const Color(0xFF64748B),
          ),
        ),
      ),
    );
  }
}
