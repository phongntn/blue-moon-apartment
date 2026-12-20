import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import '../../core/date_formatters.dart';
import '../../core/widgets/segmented_tab_bar.dart';
import '../billing/invoice_detail_screen.dart';
import 'alert_models.dart';
import 'announcement_detail_screen.dart';
import 'announcement_models.dart';

class AnnouncementsTab extends StatefulWidget {
  final ApiClient apiClient;
  final ValueChanged<int>? onUnreadCountChanged;

  const AnnouncementsTab({
    super.key,
    required this.apiClient,
    this.onUnreadCountChanged,
  });

  @override
  State<AnnouncementsTab> createState() => AnnouncementsTabState();
}

class AnnouncementsTabState extends State<AnnouncementsTab> {
  int _sectionIndex = 0; // 0 = Thông báo BQL, 1 = Nhắc hạn thanh toán
  bool _loading = true;
  bool _onlyUnread = false;
  String? _error;
  List<AnnouncementItem> _announcements = const [];

  bool _loadingAlerts = true;
  bool _openingAlert = false;
  String? _alertsError;
  List<PaymentAlertItem> _alerts = const [];

  @override
  void initState() {
    super.initState();
    refresh();
  }

  int get _unreadAnnouncements => _announcements.where((a) => !a.isRead).length;

  void _notifyUnreadCount() {
    widget.onUnreadCountChanged?.call(
      _unreadAnnouncements + _alerts.where((a) => !a.isRead).length,
    );
  }

  Future<void> refresh() {
    return Future.wait([_fetchAnnouncements(), _fetchAlerts()]);
  }

  Future<void> _fetchAlerts() async {
    setState(() {
      _loadingAlerts = true;
      _alertsError = null;
    });

    try {
      final res = await widget.apiClient.get('/alerts');
      final rawList = (res['data'] as List<dynamic>?) ?? const [];
      final list = rawList
          .map((e) => PaymentAlertItem.fromJson(e as Map<String, dynamic>))
          .toList();
      if (!mounted) return;
      setState(() => _alerts = list);
      _notifyUnreadCount();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _alertsError = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _alertsError = 'Không thể tải danh sách nhắc hạn thanh toán.';
        });
      }
    } finally {
      if (mounted) setState(() => _loadingAlerts = false);
    }
  }

  Future<void> _openAlert(PaymentAlertItem alert) async {
    if (_openingAlert) return;
    _openingAlert = true;
    try {
      if (!alert.isRead) {
        try {
          final res = await widget.apiClient.patch(
            '/alerts/${alert.id}/receipt',
            body: {'read': true},
          );
          final data = res['data'] as Map<String, dynamic>;
          final readAt = DateTime.parse(data['readAt'] as String);
          if (!mounted) return;
          setState(() {
            _alerts = _alerts
                .map((a) => a.id == alert.id ? a.copyWith(readAt: readAt) : a)
                .toList();
          });
          _notifyUnreadCount();
        } on ApiException catch (e) {
          if (!mounted) return;
          if (e.statusCode == 404) {
            setState(() {
              _alerts = _alerts.where((a) => a.id != alert.id).toList();
            });
            _notifyUnreadCount();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Lời nhắc này không còn khả dụng.')),
            );
            return;
          }
        } catch (_) {
          // Vẫn cho phép mở hóa đơn. Chỉ cập nhật đã đọc khi có xác nhận từ BE.
        }
      }

      if (!mounted) return;
      await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => InvoiceDetailScreen(
            apiClient: widget.apiClient,
            invoiceId: alert.invoiceId,
          ),
        ),
      );
      if (mounted) await _fetchAlerts();
    } finally {
      _openingAlert = false;
    }
  }

  Future<void> _fetchAnnouncements() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final res = await widget.apiClient.get('/announcements');
      final rawList = (res['data'] as List<dynamic>?) ?? const [];
      final list = rawList
          .map((e) => AnnouncementItem.fromJson(e as Map<String, dynamic>))
          .toList();
      if (!mounted) return;
      setState(() => _announcements = list);
      _notifyUnreadCount();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Không thể tải danh sách thông báo. Vui lòng thử lại.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openDetail(AnnouncementItem item) async {
    final updated = await Navigator.of(context).push<AnnouncementItem>(
      MaterialPageRoute(
        builder: (_) => AnnouncementDetailScreen(
          apiClient: widget.apiClient,
          initialAnnouncement: item,
        ),
      ),
    );
    if (!mounted) return;

    if (updated != null) {
      setState(() {
        _announcements = _announcements
            .map((a) => a.id == updated.id ? updated : a)
            .toList();
      });
      _notifyUnreadCount();
    } else {
      _fetchAnnouncements();
    }
  }

  @override
  Widget build(BuildContext context) {
    final visibleList = _onlyUnread
        ? _announcements.where((a) => !a.isRead).toList()
        : _announcements;

    return RefreshIndicator(
      onRefresh: refresh,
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
                      'Thông báo tòa nhà',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Tin tức & nhắc hạn thanh toán từ Ban quản lý',
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Làm mới',
                onPressed: (_loading || _loadingAlerts) ? null : refresh,
                icon: const Icon(Icons.refresh, color: Color(0xFF263852)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SegmentedTabBar(
            labels: [
              'Thông báo (${_announcements.length})',
              'Nhắc hạn (${_alerts.length})',
            ],
            selectedIndex: _sectionIndex,
            onChanged: (idx) => setState(() => _sectionIndex = idx),
          ),
          const SizedBox(height: 14),
          if (_sectionIndex == 1)
            ..._buildAlertsSection()
          else ...[
            _buildFilterBar(),
            const SizedBox(height: 14),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              _buildErrorCard()
            else if (visibleList.isEmpty)
              _buildEmptyStateCard()
            else
              ...visibleList.map(_buildAnnouncementCard),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildAlertsSection() {
    if (_loadingAlerts) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_alertsError != null) {
      return [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF2F2),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFDC2626)),
          ),
          child: Column(
            children: [
              Text(
                _alertsError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 13),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: _fetchAlerts,
                child: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      ];
    }
    if (_alerts.isEmpty) {
      return [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  color: Color(0xFFE2E8F0),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.notifications_paused_outlined,
                  size: 28,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Không có nhắc hạn thanh toán',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E293B),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Các nhắc nhở hóa đơn đến hạn hoặc quá hạn sẽ hiển thị tại đây.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
              ),
            ],
          ),
        ),
      ];
    }

    return _alerts.map(_buildAlertCard).toList();
  }

  Widget _buildAlertCard(PaymentAlertItem alert) {
    final unread = !alert.isRead;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: unread ? const Color(0xFFFFFBEB) : const Color(0xFFF8FAFC),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: unread ? const Color(0xFFFCD34D) : const Color(0xFFCBD5E1),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openAlert(alert),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'Nhắc hạn hóa đơn',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFB45309),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (unread)
                    const Text(
                      'Chưa đọc',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFB45309),
                      ),
                    )
                  else
                    const Text(
                      'Đã đọc',
                      style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                alert.title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: unread ? FontWeight.bold : FontWeight.w600,
                  color: const Color(0xFF1E293B),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                alert.message,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: Color(0xFF475569),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(
                    Icons.event_outlined,
                    size: 14,
                    color: Color(0xFF64748B),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Hạn TT: ${formatDateString(alert.dueDate)} · '
                      'Gửi: ${formatDateTime(alert.deliveredAt)}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: Color(0xFF64748B),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterBar() {
    return Wrap(
      spacing: 8,
      children: [
        ChoiceChip(
          label: Text('Tất cả (${_announcements.length})'),
          selected: !_onlyUnread,
          onSelected: (_) => setState(() => _onlyUnread = false),
        ),
        ChoiceChip(
          label: Text('Chưa đọc ($_unreadAnnouncements)'),
          selected: _onlyUnread,
          onSelected: (_) => setState(() => _onlyUnread = true),
        ),
      ],
    );
  }

  Widget _buildAnnouncementCard(AnnouncementItem item) {
    final unread = !item.isRead;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: unread ? const Color(0xFFEFF6FF) : const Color(0xFFF8FAFC),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: unread ? const Color(0xFF93C5FD) : const Color(0xFFCBD5E1),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openDetail(item),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      item.isBuildingWide ? 'Toàn tòa nhà' : 'Theo căn hộ',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF263852),
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (unread) ...[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFF2563EB),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'Mới',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1D4ED8),
                      ),
                    ),
                  ] else
                    const Text(
                      'Đã đọc',
                      style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                item.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: unread ? FontWeight.bold : FontWeight.w600,
                  color: const Color(0xFF1E293B),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                item.content,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: Color(0xFF475569),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.schedule_outlined,
                    size: 14,
                    color: Color(0xFF64748B),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    formatAnnouncementDateTime(item.displayTime),
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  if (item.publishedBy != null) ...[
                    const Text(
                      ' · ',
                      style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                    ),
                    Expanded(
                      child: Text(
                        item.publishedBy!.displayName,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyStateCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              color: Color(0xFFE2E8F0),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.notifications_none_outlined,
              size: 28,
              color: Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _onlyUnread
                ? 'Không có thông báo chưa đọc'
                : 'Chưa có thông báo nào',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _onlyUnread
                ? 'Bạn đã xem toàn bộ thông báo hiện có từ Ban quản lý.'
                : 'Các thông báo mới từ Ban quản lý tòa nhà sẽ hiển thị tại đây.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 14),
          if (_onlyUnread)
            OutlinedButton(
              onPressed: () => setState(() => _onlyUnread = false),
              child: const Text('Xem tất cả thông báo'),
            )
          else
            OutlinedButton(
              onPressed: _fetchAnnouncements,
              child: const Text('Làm mới'),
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
            onPressed: _fetchAnnouncements,
            child: const Text('Thử lại'),
          ),
        ],
      ),
    );
  }
}
