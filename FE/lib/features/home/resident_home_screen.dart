import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import '../announcements/announcement_models.dart';
import '../announcements/announcements_tab.dart';
import '../apartments/apartment_detail_screen.dart';
import '../apartments/apartment_models.dart';
import '../auth/login_screen.dart';
import '../billing/billing_tab.dart';
import '../parking/parking_screen.dart';
import '../requests/request_list_screen.dart';

class ResidentHomeScreen extends StatefulWidget {
  final ApiClient apiClient;
  const ResidentHomeScreen({super.key, required this.apiClient});

  @override
  State<ResidentHomeScreen> createState() => _ResidentHomeScreenState();
}

class _ResidentHomeScreenState extends State<ResidentHomeScreen> {
  int _tabIndex = 0;
  bool _loading = true;
  String? _loadError;
  List<ApartmentSummary> _apartments = const [];
  int _unreadAnnouncementCount = 0;

  @override
  void initState() {
    super.initState();
    _fetchApartments();
    _fetchUnreadAnnouncementCount();
  }

  Future<void> _fetchUnreadAnnouncementCount() async {
    try {
      final res = await widget.apiClient.get('/announcements');
      final rawList = (res['data'] as List<dynamic>?) ?? const [];
      final unread = rawList
          .map((e) => AnnouncementItem.fromJson(e as Map<String, dynamic>))
          .where((a) => !a.isRead)
          .length;
      if (mounted) {
        setState(() => _unreadAnnouncementCount = unread);
      }
    } catch (_) {
      // Không chặn màn hình trang chủ nếu chưa tải được badge thông báo.
    }
  }

  Future<void> _fetchApartments() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });

    try {
      final res = await widget.apiClient.get('/apartments');
      final rawList = (res['data'] as List<dynamic>?) ?? const [];
      final list = rawList
          .map((e) => ApartmentSummary.fromJson(e as Map<String, dynamic>))
          .toList();
      if (!mounted) return;
      setState(() => _apartments = list);
    } on ApiException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadError = 'Không thể tải danh sách căn hộ. Vui lòng thử lại.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _confirmLogout() async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đăng xuất tài khoản?'),
        content: const Text(
          'Phiên đăng nhập hiện tại sẽ kết thúc. Bạn cần đăng nhập lại để tiếp tục sử dụng.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );

    if (shouldLogout != true || !mounted) return;
    await widget.apiClient.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => LoginScreen(apiClient: widget.apiClient),
      ),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.apiClient.session.user;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: _tabIndex == 0
            ? _buildHomeTab(user?.displayName ?? user?.username ?? 'Cư dân')
            : _tabIndex == 1
            ? AnnouncementsTab(
                apiClient: widget.apiClient,
                onUnreadCountChanged: (count) {
                  if (mounted && _unreadAnnouncementCount != count) {
                    setState(() => _unreadAnnouncementCount = count);
                  }
                },
              )
            : _tabIndex == 2
            ? BillingTab(apiClient: widget.apiClient)
            : _buildProfileTab(user),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Trang chủ',
          ),
          NavigationDestination(
            icon: Badge.count(
              count: _unreadAnnouncementCount,
              isLabelVisible: _unreadAnnouncementCount > 0,
              child: const Icon(Icons.notifications_outlined),
            ),
            selectedIcon: Badge.count(
              count: _unreadAnnouncementCount,
              isLabelVisible: _unreadAnnouncementCount > 0,
              child: const Icon(Icons.notifications),
            ),
            label: 'Thông báo',
          ),
          const NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Hóa đơn',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Cá nhân',
          ),
        ],
      ),
    );
  }

  Widget _buildHomeTab(String displayName) {
    return RefreshIndicator(
      onRefresh: _fetchApartments,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Xin chào, $displayName',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Vai trò: Chủ nhà (HOMEOWNER)',
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: _confirmLogout,
                icon: const Icon(Icons.logout, size: 16),
                label: const Text('Đăng xuất'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFB91C1C),
                  side: const BorderSide(color: Color(0xFFDC2626)),
                  backgroundColor: const Color(0xFFFEF2F2),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          Text(
            'Căn hộ được gán (${_apartments.length})',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 12),

          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_loadError != null)
            _buildErrorCard()
          else if (_apartments.isEmpty)
            _buildEmptyStateCard()
          else
            ..._apartments.map(_buildApartmentCard),

          const SizedBox(height: 22),
          const Text(
            'Tiện ích cư dân',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 2.3,
            children: [
              const _UtilityTile(
                icon: Icons.people_outline,
                label: 'Nhân khẩu',
              ),
              _UtilityTile(
                icon: Icons.directions_car_outlined,
                label: 'Đỗ xe',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ParkingScreen(
                        apiClient: widget.apiClient,
                        apartments: _apartments,
                      ),
                    ),
                  );
                },
              ),
              _UtilityTile(
                icon: Icons.receipt_outlined,
                label: 'Hóa đơn',
                onTap: () => setState(() => _tabIndex = 2),
              ),
              _UtilityTile(
                icon: Icons.feedback_outlined,
                label: 'Phản ánh',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => RequestListScreen(
                        apiClient: widget.apiClient,
                        apartments: _apartments,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildApartmentCard(ApartmentSummary apt) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: const Color(0xFFF8FAFC),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      child: ListTile(
        leading: const CircleAvatar(
          backgroundColor: Color(0xFFE2E8F0),
          child: Icon(Icons.home_outlined, color: Color(0xFF263852)),
        ),
        title: Text(
          'Căn ${apt.apartmentNumber}',
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
        subtitle: Text(
          'Tầng ${apt.floorNumber} · ${apt.area} m²',
          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ApartmentDetailScreen(
                apiClient: widget.apiClient,
                apartmentId: apt.id,
                apartmentTitle: apt.apartmentNumber,
              ),
            ),
          );
          if (mounted) _fetchApartments();
        },
      ),
    );
  }

  Widget _buildEmptyStateCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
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
              Icons.home_work_outlined,
              size: 28,
              color: Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Bạn chưa được gán căn hộ nào',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Vui lòng liên hệ Ban quản lý tòa nhà để được gán quyền quản lý căn hộ.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: _fetchApartments,
            child: const Text('Làm mới danh sách'),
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
            _loadError!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 13),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: _fetchApartments,
            child: const Text('Thử lại'),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileTab(dynamic user) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Tài khoản cá nhân',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        Card(
          elevation: 0,
          color: const Color(0xFFF8FAFC),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xFFCBD5E1)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user?.displayName ?? 'Chủ nhà',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text('Username: ${user?.username ?? '-'}'),
                Text('Vai trò: ${user?.role ?? 'HOMEOWNER'}'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _confirmLogout,
          icon: const Icon(Icons.logout),
          label: const Text('Đăng xuất'),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFDC2626),
            minimumSize: const Size.fromHeight(48),
          ),
        ),
      ],
    );
  }
}

class _UtilityTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  const _UtilityTile({required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF1F5F9),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: const Color(0xFF263852)),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF1E293B),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
