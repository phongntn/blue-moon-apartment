import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import '../../core/auth_session.dart';
import '../announcements/alert_models.dart';
import '../announcements/announcement_models.dart';
import '../announcements/announcements_tab.dart';
import '../apartments/apartment_detail_screen.dart';
import '../apartments/apartment_models.dart';
import '../auth/login_screen.dart';
import '../billing/billing_tab.dart';
import '../billing/fee_and_meter_screen.dart';
import '../facilities/facilities_screen.dart';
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
  final List<bool> _initializedTabs = <bool>[true, false, false, false];
  bool _loading = true;
  String? _loadError;
  List<ApartmentSummary> _apartments = const [];
  int _unreadAnnouncementCount = 0;

  bool _loadingProfile = false;
  Map<String, dynamic>? _meProfile;

  @override
  void initState() {
    super.initState();
    _fetchApartments();
    _fetchUnreadAnnouncementCount();
    _fetchMeProfile();
  }

  void _selectTab(int index) {
    if (_tabIndex == index && _initializedTabs[index]) return;
    setState(() {
      _tabIndex = index;
      _initializedTabs[index] = true;
    });
    if (index == 3 && _meProfile == null && !_loadingProfile) {
      _fetchMeProfile();
    }
  }

  Future<void> _fetchMeProfile() async {
    setState(() => _loadingProfile = true);
    try {
      final res = await widget.apiClient.get('/me');
      final data = res['data'] as Map<String, dynamic>?;
      if (data != null && mounted) {
        setState(() => _meProfile = data);
        final current = widget.apiClient.session.user;
        final token = widget.apiClient.session.accessToken;
        if (current != null && token != null) {
          final updatedUser = AuthUser(
            id: current.id,
            username: (data['username'] as String?) ?? current.username,
            displayName:
                (data['displayName'] as String?) ?? current.displayName,
            role: (data['role'] as String?) ?? current.role,
          );
          await widget.apiClient.session.save(
            token: token,
            refresh: widget.apiClient.session.refreshToken,
            currentUser: updatedUser,
          );
        }
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingProfile = false);
    }
  }

  Future<void> _fetchUnreadAnnouncementCount() async {
    var unreadAnnouncements = 0;
    var unreadAlerts = 0;
    try {
      final res = await widget.apiClient.get('/announcements');
      final rawList = (res['data'] as List<dynamic>?) ?? const [];
      unreadAnnouncements = rawList
          .map((e) => AnnouncementItem.fromJson(e as Map<String, dynamic>))
          .where((a) => !a.isRead)
          .length;
    } catch (_) {}
    try {
      final res = await widget.apiClient.get('/alerts');
      final rawList = (res['data'] as List<dynamic>?) ?? const [];
      unreadAlerts = rawList
          .map((e) => PaymentAlertItem.fromJson(e as Map<String, dynamic>))
          .where((a) => !a.isRead)
          .length;
    } catch (_) {}
    if (mounted) {
      setState(() => _unreadAnnouncementCount = unreadAnnouncements + unreadAlerts);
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

  Future<void> _refreshHome() {
    return Future.wait([
      _fetchApartments(),
      _fetchUnreadAnnouncementCount(),
      _fetchMeProfile(),
    ]);
  }

  Future<void> _openApartmentDetail(ApartmentSummary apt) async {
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
  }

  Future<void> _openResidents() async {
    if (_apartments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bạn chưa được gán căn hộ nào để xem nhân khẩu.'),
        ),
      );
      return;
    }

    if (_apartments.length == 1) {
      await _openApartmentDetail(_apartments.first);
      return;
    }

    final selected = await showModalBottomSheet<ApartmentSummary>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Chọn căn hộ để xem nhân khẩu',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E293B),
                ),
              ),
              const SizedBox(height: 8),
              ..._apartments.map(
                (apt) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFE2E8F0),
                    child: Icon(Icons.home_outlined, color: Color(0xFF263852)),
                  ),
                  title: Text(
                    'Căn ${apt.apartmentNumber}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text('Tầng ${apt.floorNumber} · ${apt.area} m²'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(ctx).pop(apt),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (selected != null && mounted) {
      await _openApartmentDetail(selected);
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
        child: IndexedStack(
          index: _tabIndex,
          children: [
            _buildHomeTab(user?.displayName ?? user?.username ?? 'Cư dân'),
            _initializedTabs[1]
                ? AnnouncementsTab(
                    apiClient: widget.apiClient,
                    onUnreadCountChanged: (count) {
                      if (mounted && _unreadAnnouncementCount != count) {
                        setState(() => _unreadAnnouncementCount = count);
                      }
                    },
                  )
                : const SizedBox.shrink(),
            _initializedTabs[2]
                ? BillingTab(apiClient: widget.apiClient)
                : const SizedBox.shrink(),
            _initializedTabs[3]
                ? _buildProfileTab(user)
                : const SizedBox.shrink(),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: _selectTab,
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
      onRefresh: _refreshHome,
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
              _UtilityTile(
                icon: Icons.people_outline,
                label: 'Nhân khẩu',
                onTap: _openResidents,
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
                icon: Icons.bolt_outlined,
                label: 'Điện nước & Phí',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => FeeAndMeterScreen(
                        apiClient: widget.apiClient,
                        apartments: _apartments,
                      ),
                    ),
                  );
                },
              ),
              _UtilityTile(
                icon: Icons.elevator_outlined,
                label: 'Thiết bị tòa nhà',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          FacilitiesScreen(apiClient: widget.apiClient),
                    ),
                  );
                },
              ),
              _UtilityTile(
                icon: Icons.receipt_outlined,
                label: 'Hóa đơn',
                onTap: () => _selectTab(2),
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
        onTap: () => _openApartmentDetail(apt),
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

  Widget _buildProfileTab(AuthUser? user) {
    final resident = _meProfile?['resident'] as Map<String, dynamic>?;
    final displayName =
        (_meProfile?['displayName'] as String?) ??
        user?.displayName ??
        'Chủ nhà';
    final username =
        (_meProfile?['username'] as String?) ?? user?.username ?? '-';
    final role = (_meProfile?['role'] as String?) ?? user?.role ?? 'HOMEOWNER';
    final phone = resident?['phoneNumber'] as String?;
    final citizenId = resident?['citizenId'] as String?;

    return RefreshIndicator(
      onRefresh: _fetchMeProfile,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Tài khoản cá nhân',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
              if (_loadingProfile)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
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
                    displayName,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text('Tên đăng nhập: $username'),
                  const SizedBox(height: 4),
                  Text('Vai trò: $role'),
                  if (phone != null && phone.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text('Số điện thoại: $phone'),
                  ],
                  if (citizenId != null && citizenId.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text('CCCD: $citizenId'),
                  ],
                  const SizedBox(height: 4),
                  Text('Số căn hộ sở hữu: ${_apartments.length}'),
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
      ),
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
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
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
}
