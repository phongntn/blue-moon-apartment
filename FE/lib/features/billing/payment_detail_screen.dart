import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import 'billing_badges.dart';
import 'billing_models.dart';

class PaymentDetailScreen extends StatefulWidget {
  final ApiClient apiClient;
  final String paymentId;
  final PaymentItem? initialPayment;

  const PaymentDetailScreen({
    super.key,
    required this.apiClient,
    required this.paymentId,
    this.initialPayment,
  });

  @override
  State<PaymentDetailScreen> createState() => _PaymentDetailScreenState();
}

class _PaymentDetailScreenState extends State<PaymentDetailScreen> {
  PaymentItem? _payment;
  bool _loading = true;
  bool _cancelling = false;
  bool _changed = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _payment = widget.initialPayment;
    _loadPayment();
  }

  Future<void> _loadPayment() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final res = await widget.apiClient.get('/payments/${widget.paymentId}');
      final item = PaymentItem.fromJson(res['data'] as Map<String, dynamic>);
      if (!mounted) return;
      setState(() => _payment = item);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _error = e.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không thể tải chi tiết giao dịch.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _confirmCancel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hủy yêu cầu thanh toán?'),
        content: const Text(
          'Số tiền đang tạm giữ sẽ được giải phóng để bạn có thể tạo giao dịch mới cho hóa đơn.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Đóng'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            child: const Text('Hủy giao dịch'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _cancelling = true);
    try {
      final res =
          await widget.apiClient.post('/payments/${widget.paymentId}/cancel');
      final updated = PaymentItem.fromJson(res['data'] as Map<String, dynamic>);
      if (!mounted) return;
      setState(() {
        _payment = updated;
        _changed = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã hủy yêu cầu thanh toán.')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không thể hủy giao dịch. Vui lòng thử lại.')),
      );
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  Future<void> _copyReference(String ref) async {
    await Clipboard.setData(ClipboardData(text: ref));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Đã sao chép mã giao dịch.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final payment = _payment;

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
          title: const Text('Chi tiết thanh toán'),
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF1E293B),
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(_changed),
          ),
        ),
        body: _loading && payment == null
            ? const Center(child: CircularProgressIndicator())
            : _error != null && payment == null
                ? _buildErrorView()
                : payment == null
                    ? const SizedBox.shrink()
                    : RefreshIndicator(
                        onRefresh: _loadPayment,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                          children: [
                            _buildHeaderCard(payment),
                            const SizedBox(height: 14),
                            if (payment.isPending) ...[
                              _buildPendingInstruction(payment),
                              const SizedBox(height: 14),
                            ],
                            if (payment.status == 'FAILED' &&
                                payment.failureReason != null) ...[
                              _buildFailureCard(payment.failureReason!),
                              const SizedBox(height: 14),
                            ],
                            _buildInfoCard(payment),
                            const SizedBox(height: 18),
                            const Text(
                              'Hóa đơn được phân bổ',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1E293B),
                              ),
                            ),
                            const SizedBox(height: 10),
                            if (payment.allocations.isEmpty)
                              const Text(
                                'Không có thông tin phân bổ hóa đơn.',
                                style: TextStyle(color: Color(0xFF64748B)),
                              )
                            else
                              ...payment.allocations.map(_buildAllocationCard),
                            if (payment.isPending) ...[
                              const SizedBox(height: 20),
                              OutlinedButton.icon(
                                onPressed: _cancelling ? null : _confirmCancel,
                                icon: const Icon(Icons.cancel_outlined),
                                label: Text(
                                  _cancelling
                                      ? 'Đang hủy giao dịch...'
                                      : 'Hủy yêu cầu thanh toán',
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFFB91C1C),
                                  side:
                                      const BorderSide(color: Color(0xFFDC2626)),
                                  backgroundColor: const Color(0xFFFEF2F2),
                                  minimumSize: const Size.fromHeight(48),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
      ),
    );
  }

  Widget _buildHeaderCard(PaymentItem payment) {
    final style = paymentStatusStyle(payment.status);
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
                  paymentMethodLabel(payment.method),
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            formatVnd(payment.amount),
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Mã tham chiếu: ${payment.reference}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF475569),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Sao chép mã',
                onPressed: () => _copyReference(payment.reference),
                icon: const Icon(
                  Icons.copy_outlined,
                  size: 18,
                  color: Color(0xFF263852),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPendingInstruction(PaymentItem payment) {
    final isTransfer = payment.method == 'BANK_TRANSFER';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF93C5FD)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isTransfer
                ? 'Hướng dẫn chuyển khoản'
                : 'Thanh toán tiền mặt tại Ban quản lý',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1E3A8A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isTransfer
                ? 'Vui lòng chuyển đúng số tiền ${formatVnd(payment.amount)} với nội dung ghi mã "${payment.reference}" để Ban quản lý đối soát và xác nhận.'
                : 'Vui lòng nộp ${formatVnd(payment.amount)} tại quầy Ban quản lý và cung cấp mã "${payment.reference}" để nhân viên xuất biên lai xác nhận.',
            style: const TextStyle(
              fontSize: 12,
              height: 1.5,
              color: Color(0xFF1E40AF),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFailureCard(String reason) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFB91C1C), size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Lý do từ chối: $reason',
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFFB91C1C),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoCard(PaymentItem payment) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          _DetailRow(
            label: 'Thời gian tạo',
            value: formatBillingDateTime(payment.initiatedAt),
          ),
          if (payment.expiresAt != null) ...[
            const SizedBox(height: 8),
            _DetailRow(
              label: 'Hết hạn giữ tiền',
              value: formatBillingDateTime(payment.expiresAt!),
            ),
          ],
          if (payment.confirmedAt != null) ...[
            const SizedBox(height: 8),
            _DetailRow(
              label: 'Thời gian xác nhận',
              value: formatBillingDateTime(payment.confirmedAt!),
            ),
          ],
          if (payment.providerReference != null) ...[
            const SizedBox(height: 8),
            _DetailRow(
              label: 'Mã chứng từ / giao dịch NH',
              value: payment.providerReference!,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAllocationCard(PaymentAllocation alloc) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: const Color(0xFFF8FAFC),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      child: ListTile(
        title: Text(
          alloc.invoiceNumber,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
        subtitle: Text(
          '${alloc.apartmentNumber != null ? 'Căn ${alloc.apartmentNumber} · ' : ''}'
          '${formatPeriodLabel(alloc.period)}',
          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
        ),
        trailing: Text(
          formatVnd(alloc.amount),
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: Color(0xFF1E293B),
          ),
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
            const Icon(Icons.error_outline, size: 48, color: Color(0xFFDC2626)),
            const SizedBox(height: 12),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _loadPayment,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF263852),
              ),
              child: const Text('Thử lại'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1E293B),
            ),
          ),
        ),
      ],
    );
  }
}
