import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import 'apartment_detail_view.dart';
import 'apartment_models.dart';
import 'operation_map/operation_map_view.dart';

class ApartmentsView extends StatefulWidget {
  final ApiClient apiClient;
  const ApartmentsView({super.key, required this.apiClient});

  @override
  State<ApartmentsView> createState() => _ApartmentsViewState();
}

class _ApartmentsViewState extends State<ApartmentsView> {
  final _searchCtrl = TextEditingController();

  bool _loading = true;
  String? _error;
  List<ApartmentSummary> _apartments = const [];
  int? _selectedFloor;
  ApartmentSummary? _selectedApartment;
  bool _showMap = false;

  @override
  void initState() {
    super.initState();
    _fetchApartments();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchApartments() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final res = await widget.apiClient.get('/apartments');
      final raw = (res['data'] as List<dynamic>?) ?? const [];
      final list = raw
          .map((e) => ApartmentSummary.fromJson(e as Map<String, dynamic>))
          .toList();
      if (!mounted) return;
      setState(() => _apartments = list);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không thể tải danh sách căn hộ.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<ApartmentSummary> get _filteredApartments {
    final query = _searchCtrl.text.trim().toLowerCase();
    return _apartments.where((apt) {
      final matchQuery =
          query.isEmpty || apt.apartmentNumber.toLowerCase().contains(query);
      final matchFloor =
          _selectedFloor == null || apt.floorNumber == _selectedFloor;
      return matchQuery && matchFloor;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final active = _selectedApartment;
    if (active != null) {
      return ApartmentDetailView(
        apiClient: widget.apiClient,
        apartmentId: active.id,
        apartmentTitle: active.apartmentNumber,
        onBack: () {
          setState(() => _selectedApartment = null);
          _fetchApartments();
        },
      );
    }

    final floors = _apartments.map((a) => a.floorNumber).toSet().toList()
      ..sort();
    final filtered = _filteredApartments;

    return DefaultTabController(
      length: 2,
      initialIndex: _showMap ? 1 : 0,
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Quản lý Căn hộ',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _showMap
                          ? 'Blue Moon Apartment · Giám sát căn hộ và thiết bị công cộng'
                          : 'Danh sách căn hộ thuộc tòa nhà Blue Moon (GET /api/v1/apartments)',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
                if (!_showMap)
                  OutlinedButton.icon(
                    onPressed: _loading ? null : _fetchApartments,
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('Làm mới'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: const Color(0xFF235AC6),
              indicatorColor: const Color(0xFF235AC6),
              dividerColor: const Color(0xFFD5DEEA),
              onTap: (index) => setState(() => _showMap = index == 1),
              tabs: const [
                Tab(text: 'Danh sách căn hộ'),
                Tab(text: 'Bản đồ vận hành'),
              ],
            ),
            const SizedBox(height: 16),
            if (_showMap)
              Expanded(child: OperationMapView(apiClient: widget.apiClient))
            else ...[
              // Filter bar (A1)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          isDense: true,
                          prefixIcon: Icon(Icons.search, size: 18),
                          hintText: 'Tìm theo mã căn (VD: A101)...',
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    DropdownButtonHideUnderline(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFF94A3B8)),
                        ),
                        child: DropdownButton<int?>(
                          value: _selectedFloor,
                          hint: const Text('Tầng: Tất cả'),
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text('Tầng: Tất cả'),
                            ),
                            ...floors.map(
                              (f) => DropdownMenuItem<int?>(
                                value: f,
                                child: Text('Tầng $f'),
                              ),
                            ),
                          ],
                          onChanged: (v) => setState(() => _selectedFloor = v),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                    ? _buildErrorView()
                    : _buildTable(filtered),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTable(List<ApartmentSummary> items) {
    if (items.isEmpty) {
      return const Center(
        child: Text(
          'Không tìm thấy căn hộ nào phù hợp.',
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
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            decoration: const BoxDecoration(
              color: Color(0xFFE2E8F0),
              borderRadius: BorderRadius.vertical(top: Radius.circular(9)),
            ),
            child: const Row(
              children: [
                Expanded(
                  flex: 1,
                  child: Text(
                    'ID',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Mã căn',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Tầng',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Diện tích',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Thao tác',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, color: Color(0xFFE2E8F0)),
              itemBuilder: (context, idx) {
                final apt = items[idx];
                return InkWell(
                  onTap: () => setState(() => _selectedApartment = apt),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(flex: 1, child: Text('#${apt.id}')),
                        Expanded(
                          flex: 2,
                          child: Text(
                            apt.apartmentNumber,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text('Tầng ${apt.floorNumber}'),
                        ),
                        Expanded(flex: 2, child: Text('${apt.area} m²')),
                        Expanded(
                          flex: 2,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              onPressed: () =>
                                  setState(() => _selectedApartment = apt),
                              child: const Text('Xem chi tiết →'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_error!, style: const TextStyle(color: Color(0xFFB91C1C))),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _fetchApartments,
            child: const Text('Thử lại'),
          ),
        ],
      ),
    );
  }
}
