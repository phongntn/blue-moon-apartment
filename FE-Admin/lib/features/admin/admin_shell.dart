import 'package:material_ui/material_ui.dart';
import '../../core/api_client.dart';
import '../accounts/accounts_view.dart';
import '../apartments/apartments_view.dart';
import '../auth/login_screen.dart';
import '../billing/debt_payments_view.dart';
import '../billing/invoices_view.dart';
import '../utilities/utilities_view.dart';

class AdminShell extends StatefulWidget {
  final ApiClient apiClient;
  const AdminShell({super.key, required this.apiClient});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _selectedIndex = 2; // Mặc định mở mục Quản lý Căn hộ

  static const _menuItems = [
    'Tổng quan',
    'Quản lý Tài khoản',
    'Quản lý Căn hộ',
    'Điện & Nước',
    'Quản lý Hóa đơn',
    'Xử lý Phản ánh',
    'Theo dõi Công nợ',
  ];

  Future<void> _handleLogout() async {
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
      body: Row(
        children: [
          // Sidebar trái (250px)
          Material(
            color: const Color(0xFFF0F2F7),
            child: SizedBox(
              width: 250,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'BLUE MOON · BQL',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const Text(
                  'Management Portal',
                  style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: ListView.separated(
                    itemCount: _menuItems.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 4),
                    itemBuilder: (context, index) {
                      final active = index == _selectedIndex;
                      return ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        tileColor: active ? const Color(0xFF263852) : null,
                        title: Text(
                          _menuItems[index],
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight:
                                active ? FontWeight.w600 : FontWeight.w500,
                            color: active
                                ? Colors.white
                                : const Color(0xFF1E293B),
                          ),
                        ),
                        onTap: () => setState(() => _selectedIndex = index),
                      );
                    },
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.displayName ?? user?.username ?? 'Admin',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'Role: ${user?.role ?? 'ADMIN'}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _handleLogout,
                  icon: const Icon(Icons.logout, size: 16),
                  label: const Text('Đăng xuất'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFB91C1C),
                    side: const BorderSide(color: Color(0xFFDC2626)),
                    backgroundColor: const Color(0xFFFEF2F2),
                  ),
                ),
              ],
            ),
          ),
            ),
          ),

          // Workspace chính bên phải
          Expanded(
            child: switch (_selectedIndex) {
              1 => AccountsView(apiClient: widget.apiClient),
              2 => ApartmentsView(apiClient: widget.apiClient),
              3 => UtilitiesView(apiClient: widget.apiClient),
              4 => InvoicesView(apiClient: widget.apiClient),
              6 => DebtPaymentsView(apiClient: widget.apiClient),
              _ => Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _menuItems[_selectedIndex],
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Phân hệ này sẽ được tích hợp trong bước tiếp theo.',
                        style: TextStyle(color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
            },
          ),
        ],
      ),
    );
  }
}