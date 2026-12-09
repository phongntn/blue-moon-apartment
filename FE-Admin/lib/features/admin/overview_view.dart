import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';

class OverviewView extends StatefulWidget {
  final ApiClient apiClient;
  final void Function(int tabIndex) onNavigateTab;

  const OverviewView({
    super.key,
    required this.apiClient,
    required this.onNavigateTab,
  });

  @override
  State<OverviewView> createState() => _OverviewViewState();
}

class _OverviewViewState extends State<OverviewView> {
  bool _loading = true;
  String? _warning;

  int _totalApartments = 0;
  int _unpaidInvoicesCount = 0;
  double _totalOutstanding = 0;
  int _pendingPaymentsCount = 0;
  int _openServiceRequestsCount = 0;
  int _attentionFacilitiesCount = 0;
  int _totalFacilitiesCount = 0;
  int _pendingParkingCount = 0;
  int _publishedAnnouncementsCount = 0;

  @override
  void initState() {
    super.initState();
    _loadMetrics();
  }

  Future<List<dynamic>?> _safeGetList(String path) async {
    try {
      final res = await widget.apiClient.get(path);
      return (res['data'] as List<dynamic>?) ?? const [];
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadMetrics() async {
    setState(() {
      _loading = true;
      _warning = null;
    });

    final results = await Future.wait([
      _safeGetList('/apartments'),
      _safeGetList('/invoices?status=ISSUED'),
      _safeGetList('/payments?status=PENDING'),
      _safeGetList('/service-requests'),
      _safeGetList('/facilities'),
      _safeGetList('/parking-registrations?status=PENDING'),
      _safeGetList('/announcements?status=PUBLISHED'),
    ]);

    if (!mounted) return;

    final failedCount = results.where((e) => e == null).length;

    final apartments = results[0] ?? const [];
    final invoices = results[1] ?? const [];
    final pendingPayments = results[2] ?? const [];
    final serviceRequests = results[3] ?? const [];
    final facilities = results[4] ?? const [];
    final pendingParking = results[5] ?? const [];
    final publishedAnnouncements = results[6] ?? const [];

    var unpaidCount = 0;
    var debtSum = 0.0;
    for (final raw in invoices) {
      final map = raw as Map<String, dynamic>;
      final outstanding =
          double.tryParse((map['outstandingAmount'] ?? '0').toString()) ?? 0.0;
      if (outstanding > 0) {
        unpaidCount++;
        debtSum += outstanding;
      }
    }

    var openRequests = 0;
    for (final raw in serviceRequests) {
      final status = (raw as Map<String, dynamic>)['status']?.toString();
      if (status == 'NEW' || status == 'IN_PROGRESS') {
        openRequests++;
      }
    }

    var attentionFacilities = 0;
    for (final raw in facilities) {
      final status = (raw as Map<String, dynamic>)['status']?.toString();
      if (status != 'OPERATIONAL') {
        attentionFacilities++;
      }
    }

    setState(() {
      _totalApartments = apartments.length;
      _unpaidInvoicesCount = unpaidCount;
      _totalOutstanding = debtSum;
      _pendingPaymentsCount = pendingPayments.length;
      _openServiceRequestsCount = openRequests;
      _totalFacilitiesCount = facilities.length;
      _attentionFacilitiesCount = attentionFacilities;
      _pendingParkingCount = pendingParking.length;
      _publishedAnnouncementsCount = publishedAnnouncements.length;
      _warning = failedCount > 0
          ? 'Một số phân hệ chưa trả dữ liệu ($failedCount nguồn lỗi).'
          : null;
      _loading = false;
    });
  }

  String _formatVnd(double amount) {
    final rounded = amount.round().toString();
    final buf = StringBuffer();
    for (var i = 0; i < rounded.length; i++) {
      final revIdx = rounded.length - i;
      buf.write(rounded[i]);
      if (revIdx > 1 && revIdx % 3 == 1) {
        buf.write(',');
      }
    }
    return '${buf.toString()} đ';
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
                    'Tổng quan Vận hành Chung cư',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Số liệu tổng hợp theo thời gian thực và lối tắt xử lý công việc.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                ],
              ),
              OutlinedButton.icon(
                onPressed: _loading ? null : _loadMetrics,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Cập nhật số liệu'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (_warning != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFCD34D)),
                ),
                child: Text(
                  _warning!,
                  style: const TextStyle(color: Color(0xFF92400E), fontSize: 12),
                ),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 14,
                          runSpacing: 14,
                          children: [
                            _KpiCard(
                              title: 'Tổng số căn hộ',
                              value: '$_totalApartments',
                              subtitle: 'Quản lý hồ sơ & cư dân',
                              icon: Icons.apartment,
                              accent: const Color(0xFF1E3A5F),
                              onTap: () => widget.onNavigateTab(2),
                            ),
                            _KpiCard(
                              title: 'Công nợ chưa thu',
                              value: _formatVnd(_totalOutstanding),
                              subtitle:
                                  '$_unpaidInvoicesCount hóa đơn còn dư nợ',
                              icon: Icons.receipt_long,
                              accent: const Color(0xFFB45309),
                              onTap: () => widget.onNavigateTab(6),
                            ),
                            _KpiCard(
                              title: 'Thanh toán chờ duyệt',
                              value: '$_pendingPaymentsCount',
                              subtitle: 'Đối soát phiếu thu hộ / chuyển khoản',
                              icon: Icons.payments_outlined,
                              accent: const Color(0xFF0369A1),
                              onTap: () => widget.onNavigateTab(6),
                            ),
                            _KpiCard(
                              title: 'Phản ánh cần xử lý',
                              value: '$_openServiceRequestsCount',
                              subtitle: 'Trạng thái NEW / IN_PROGRESS',
                              icon: Icons.support_agent,
                              accent: const Color(0xFFB91C1C),
                              onTap: () => widget.onNavigateTab(5),
                            ),
                            _KpiCard(
                              title: 'Thiết bị cần lưu ý',
                              value:
                                  '$_attentionFacilitiesCount / $_totalFacilitiesCount',
                              subtitle: 'Bảo trì / hỏng / ngừng hoạt động',
                              icon: Icons.build_circle_outlined,
                              accent: const Color(0xFF7C3AED),
                              onTap: () => widget.onNavigateTab(8),
                            ),
                            _KpiCard(
                              title: 'Đăng ký gửi xe chờ duyệt',
                              value: '$_pendingParkingCount',
                              subtitle: 'Cấp duyệt & phát hành vé tháng',
                              icon: Icons.local_parking,
                              accent: const Color(0xFF15803D),
                              onTap: () => widget.onNavigateTab(9),
                            ),
                            _KpiCard(
                              title: 'Thông báo đang phát hành',
                              value: '$_publishedAnnouncementsCount',
                              subtitle: 'Bảng tin cư dân toàn tòa nhà',
                              icon: Icons.campaign_outlined,
                              accent: const Color(0xFF0F766E),
                              onTap: () => widget.onNavigateTab(7),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        const Text(
                          'Lối tắt thao tác nhanh',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => widget.onNavigateTab(3),
                              icon: const Icon(Icons.electric_bolt, size: 16),
                              label: const Text('Ghi chỉ số Điện & Nước'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => widget.onNavigateTab(4),
                              icon: const Icon(Icons.description, size: 16),
                              label: const Text('Phát hành Hóa đơn'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => widget.onNavigateTab(5),
                              icon: const Icon(Icons.forum_outlined, size: 16),
                              label: const Text('Xử lý Phản ánh'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => widget.onNavigateTab(7),
                              icon: const Icon(Icons.campaign, size: 16),
                              label: const Text('Soạn Thông báo'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => widget.onNavigateTab(8),
                              icon: const Icon(Icons.engineering, size: 16),
                              label: const Text('Kiểm tra Cơ sở vật chất'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => widget.onNavigateTab(9),
                              icon: const Icon(Icons.directions_car, size: 16),
                              label: const Text('Quản lý Gửi xe'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;

  const _KpiCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 260,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF475569),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: accent,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
          ],
        ),
      ),
    );
  }
}
