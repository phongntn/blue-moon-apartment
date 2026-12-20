import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import '../apartments/apartment_models.dart';
import 'billing_modals.dart';
import 'billing_models.dart';

class InvoicesView extends StatefulWidget {
  final ApiClient apiClient;
  const InvoicesView({super.key, required this.apiClient});

  @override
  State<InvoicesView> createState() => _InvoicesViewState();
}

class _InvoicesViewState extends State<InvoicesView> {
  bool _loading = true;
  String? _error;

  List<ApartmentSummary> _apartments = const [];
  List<InvoiceSummary> _invoices = const [];

  String? _filterApartmentId;
  String? _filterStatus;
  final _periodCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _initLoad();
  }

  @override
  void dispose() {
    _periodCtrl.dispose();
    super.dispose();
  }

  Future<void> _initLoad() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final aptRes = await widget.apiClient.get('/apartments');
      final aptRaw = (aptRes['data'] as List<dynamic>?) ?? const [];
      if (!mounted) return;
      setState(() {
        _apartments = aptRaw
            .map((e) => ApartmentSummary.fromJson(e as Map<String, dynamic>))
            .toList();
      });
      await _fetchInvoices();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Không thể tải dữ liệu hóa đơn.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _fetchInvoices() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final params = <String, String>{};
    if (_filterApartmentId != null) params['apartmentId'] = _filterApartmentId!;
    if (_filterStatus != null) params['status'] = _filterStatus!;
    final period = _periodCtrl.text.trim();
    if (period.isNotEmpty) params['period'] = period;

    final query = params.isEmpty
        ? ''
        : '?${Uri(queryParameters: params).query}';

    try {
      final res = await widget.apiClient.get('/invoices$query');
      final raw = (res['data'] as List<dynamic>?) ?? const [];
      if (!mounted) return;
      setState(() {
        _invoices = raw
            .map((e) => InvoiceSummary.fromJson(e as Map<String, dynamic>))
            .toList();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Không thể tải danh sách hóa đơn.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openIssueModal() async {
    if (_apartments.isEmpty) return;
    final issued = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => IssueInvoiceModal(
        apiClient: widget.apiClient,
        apartments: _apartments,
      ),
    );
    if (issued == true && mounted) _fetchInvoices();
  }

  Future<void> _openDetailModal(InvoiceSummary inv) async {
    await showDialog<void>(
      context: context,
      builder: (_) => InvoiceDetailModal(
        apiClient: widget.apiClient,
        invoiceId: inv.id,
      ),
    );
  }

  Future<void> _openCreatePaymentModal(InvoiceSummary inv) async {
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CreatePaymentModal(
        apiClient: widget.apiClient,
        invoice: inv,
      ),
    );
    if (created == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Đã tạo giao dịch thanh toán PENDING. Vào tab Theo dõi Công nợ để xác nhận thu.',
          ),
        ),
      );
      _fetchInvoices();
    }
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
                    'Quản lý Hóa đơn',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Xem trước, phát hành hóa đơn hàng tháng và theo dõi trạng thái thanh toán.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                ],
              ),
              FilledButton.icon(
                onPressed: _apartments.isEmpty ? null : _openIssueModal,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Lập & Phát hành Hóa đơn'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF263852),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          Container(
            padding: const EdgeInsets.all(14),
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
                    initialValue: _filterApartmentId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Căn hộ',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('Tất cả')),
                      ..._apartments.map(
                        (a) => DropdownMenuItem(
                          value: a.id,
                          child: Text('Căn ${a.apartmentNumber}'),
                        ),
                      ),
                    ],
                    onChanged: (v) {
                      setState(() => _filterApartmentId = v);
                      _fetchInvoices();
                    },
                  ),
                ),
                SizedBox(
                  width: 140,
                  child: TextField(
                    controller: _periodCtrl,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Kỳ',
                      hintText: 'YYYY-MM',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                SizedBox(
                  width: 160,
                  child: DropdownButtonFormField<String?>(
                    initialValue: _filterStatus,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Trạng thái HĐ',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: null, child: Text('Tất cả')),
                      DropdownMenuItem(value: 'ISSUED', child: Text('ISSUED')),
                      DropdownMenuItem(value: 'DRAFT', child: Text('DRAFT')),
                      DropdownMenuItem(
                          value: 'CANCELLED', child: Text('CANCELLED')),
                    ],
                    onChanged: (v) {
                      setState(() => _filterStatus = v);
                      _fetchInvoices();
                    },
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _loading ? null : _fetchInvoices,
                  icon: const Icon(Icons.search, size: 16),
                  label: const Text('Lọc / Làm mới'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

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
                              onPressed: _fetchInvoices,
                              child: const Text('Thử lại'),
                            ),
                          ],
                        ),
                      )
                    : _buildTable(),
          ),
        ],
      ),
    );
  }

  Widget _buildTable() {
    if (_invoices.isEmpty) {
      return const Center(
        child: Text(
          'Chưa có hóa đơn nào phù hợp.',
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
                  child: Text('Số HĐ',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 1,
                  child: Text('Căn',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 1,
                  child: Text('Kỳ',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('Tổng tiền',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('Công nợ còn lại',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('Trạng thái TT',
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
              itemCount: _invoices.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, color: Color(0xFFE2E8F0)),
              itemBuilder: (context, idx) {
                final inv = _invoices[idx];
                final payable = int.tryParse(inv.payableAmount) ?? 0;
                final outstanding = int.tryParse(inv.outstandingAmount) ?? 0;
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
                      Expanded(flex: 1, child: Text(inv.period)),
                      Expanded(flex: 2, child: Text('${inv.totalAmount} đ')),
                      Expanded(
                        flex: 2,
                        child: Text(
                          '${inv.outstandingAmount} đ',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: inv.outstandingAmount == '0'
                                ? const Color(0xFF15803D)
                                : const Color(0xFFB91C1C),
                          ),
                        ),
                      ),
                      Expanded(flex: 2, child: Text(inv.paymentStatus)),
                      Expanded(
                        flex: 2,
                        child: Wrap(
                          spacing: 4,
                          children: [
                            TextButton(
                              onPressed: () => _openDetailModal(inv),
                              child: const Text('Chi tiết'),
                            ),
                            if (payable > 0 && inv.status == 'ISSUED')
                              TextButton(
                                onPressed: () => _openCreatePaymentModal(inv),
                                child: const Text('Tạo phiếu thu'),
                              ),
                            if (outstanding > 0 && inv.status == 'ISSUED')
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
