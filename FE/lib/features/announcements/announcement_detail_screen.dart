import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import 'announcement_models.dart';

class AnnouncementDetailScreen extends StatefulWidget {
  final ApiClient apiClient;
  final AnnouncementItem initialAnnouncement;

  const AnnouncementDetailScreen({
    super.key,
    required this.apiClient,
    required this.initialAnnouncement,
  });

  @override
  State<AnnouncementDetailScreen> createState() =>
      _AnnouncementDetailScreenState();
}

class _AnnouncementDetailScreenState extends State<AnnouncementDetailScreen> {
  late AnnouncementItem _item;
  bool _loading = true;
  bool _markingRead = false;
  bool _notAvailable = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _item = widget.initialAnnouncement;
    _loadAndMarkRead();
  }

  Future<void> _loadAndMarkRead() async {
    setState(() {
      _loading = true;
      _error = null;
      _notAvailable = false;
    });

    try {
      final detailRes =
          await widget.apiClient.get('/announcements/${widget.initialAnnouncement.id}');
      var latest = AnnouncementItem.fromJson(
        detailRes['data'] as Map<String, dynamic>,
      );

      if (!mounted) return;
      setState(() {
        _item = latest;
        _loading = false;
      });

      if (!latest.isRead) {
        setState(() => _markingRead = true);
        try {
          final readRes = await widget.apiClient.post(
            '/announcements/${latest.id}/read',
          );
          latest = AnnouncementItem.fromJson(
            readRes['data'] as Map<String, dynamic>,
          );
          if (mounted) {
            setState(() => _item = latest);
          }
        } catch (_) {
          // Không chặn hiển thị nội dung nếu đánh dấu đã đọc lỗi tạm thời.
        } finally {
          if (mounted) {
            setState(() => _markingRead = false);
          }
        }
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 404 || e.statusCode == 403) {
        setState(() {
          _notAvailable = true;
          _error = 'Thông báo này không còn khả dụng hoặc đã hết hạn.';
          _loading = false;
        });
      } else {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Không thể tải chi tiết thông báo. Vui lòng thử lại.';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.of(context).pop(_item);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          title: const Text('Chi tiết thông báo'),
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF1E293B),
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(_item),
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? _buildErrorView()
                : RefreshIndicator(
                    onRefresh: _loadAndMarkRead,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                      children: [
                        _buildMetaBadges(),
                        const SizedBox(height: 12),
                        Text(
                          _item.title,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1E293B),
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _buildInfoCard(),
                        const SizedBox(height: 18),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: SelectableText(
                            _item.content,
                            style: const TextStyle(
                              fontSize: 15,
                              height: 1.6,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _buildMetaBadges() {
    final audienceLabel =
        _item.isBuildingWide ? 'Toàn tòa nhà' : 'Gửi riêng căn hộ';
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _ChipBadge(
          icon: _item.isBuildingWide
              ? Icons.apartment_outlined
              : Icons.home_outlined,
          label: audienceLabel,
          backgroundColor: const Color(0xFFF1F5F9),
          borderColor: const Color(0xFFCBD5E1),
          textColor: const Color(0xFF263852),
        ),
        if (_item.isRead)
          const _ChipBadge(
            icon: Icons.mark_email_read_outlined,
            label: 'Đã đọc',
            backgroundColor: Color(0xFFECFDF5),
            borderColor: Color(0xFFA7F3D0),
            textColor: Color(0xFF047857),
          )
        else
          _ChipBadge(
            icon: Icons.mark_email_unread_outlined,
            label: _markingRead ? 'Đang đánh dấu đã đọc...' : 'Chưa đọc',
            backgroundColor: const Color(0xFFEFF6FF),
            borderColor: const Color(0xFFBFDBFE),
            textColor: const Color(0xFF1D4ED8),
          ),
      ],
    );
  }

  Widget _buildInfoCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _InfoRow(
            icon: Icons.schedule_outlined,
            label: 'Thời gian đăng',
            value: formatAnnouncementDateTime(_item.displayTime),
          ),
          if (_item.publishedBy != null) ...[
            const SizedBox(height: 6),
            _InfoRow(
              icon: Icons.person_outline,
              label: 'Người đăng',
              value: _item.publishedBy!.displayName,
            ),
          ],
          if (_item.expiresAt != null) ...[
            const SizedBox(height: 6),
            _InfoRow(
              icon: Icons.event_busy_outlined,
              label: 'Hiệu lực đến',
              value: formatAnnouncementDateTime(_item.expiresAt!),
            ),
          ],
          if (_item.readAt != null) ...[
            const SizedBox(height: 6),
            _InfoRow(
              icon: Icons.done_all,
              label: 'Đã xem lúc',
              value: formatAnnouncementDateTime(_item.readAt!),
            ),
          ],
        ],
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
              _notAvailable ? Icons.notifications_off_outlined : Icons.error_outline,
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
                  ? () => Navigator.of(context).pop(_item)
                  : _loadAndMarkRead,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF263852),
              ),
              child: Text(_notAvailable ? 'Quay lại danh sách' : 'Thử lại'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChipBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color borderColor;
  final Color textColor;

  const _ChipBadge({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.borderColor,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: textColor),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 15, color: const Color(0xFF64748B)),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
        ),
        Expanded(
          child: Text(
            value,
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
