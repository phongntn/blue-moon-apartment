import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import 'basement_layout.dart';
import 'operations_models.dart';

const _ink = Color(0xFF263852);
const _muted = Color(0xFF50647B);
const _line = Color(0xFFD5DEEA);
const _surface = Color(0xFFF6F8FC);

class BasementPlan extends StatefulWidget {
  const BasementPlan({
    super.key,
    required this.apiClient,
    required this.floor,
    required this.onFloorChanged,
  });

  final ApiClient apiClient;
  final String floor;
  final ValueChanged<String> onFloorChanged;

  @override
  State<BasementPlan> createState() => _BasementPlanState();
}

class _BasementPlanState extends State<BasementPlan> {
  final _horizontalScroll = ScrollController();
  late Future<List<MapBasement>> _basements = _loadBasements();

  Future<List<MapBasement>> _loadBasements() async {
    final response = await widget.apiClient.get('/operation-map/basements');
    return (response['data'] as List)
        .cast<Map<String, dynamic>>()
        .map(MapBasement.fromJson)
        .toList();
  }

  void _refresh() {
    setState(() {
      _basements = _loadBasements();
    });
  }

  @override
  void dispose() {
    _horizontalScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: _line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: FutureBuilder<List<MapBasement>>(
              future: _basements,
              builder: _buildPanel,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPanel(
    BuildContext context,
    AsyncSnapshot<List<MapBasement>> snapshot,
  ) {
    final loading = snapshot.connectionState != ConnectionState.done;
    final basements = snapshot.data ?? const <MapBasement>[];
    final basement = basements
        .where((b) => b.floor == widget.floor)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    for (final floor in const ['B1', 'B2', 'B3'])
                      ButtonSegment(value: floor, label: Text('Hầm $floor')),
                  ],
                  selected: {widget.floor},
                  onSelectionChanged: (value) =>
                      widget.onFloorChanged(value.single),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Làm mới trạng thái ô đỗ',
              onPressed: loading ? null : _refresh,
              icon: const Icon(Icons.refresh, size: 20),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (loading)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else
          Expanded(
            child: SingleChildScrollView(
              key: PageStorageKey(widget.floor),
              child: basement == null
                  ? Column(
                      children: [
                        Text(
                          snapshot.error is ApiException
                              ? (snapshot.error as ApiException).message
                              : 'Không có dữ liệu mặt bằng cho hầm ${widget.floor}.',
                          textAlign: TextAlign.center,
                        ),
                        TextButton(
                          onPressed: _refresh,
                          child: const Text('Thử lại'),
                        ),
                      ],
                    )
                  : _buildPlan(context, basement),
            ),
          ),
      ],
    );
  }

  Widget _buildPlan(BuildContext context, MapBasement basement) {
    final floor = basement.floor;
    final layout = BasementLayout(floor);
    final spacesByCode = {
      for (final space in basement.spaces) space.code: space,
    };
    final displayed = [
      for (final code in layout.slots.keys) ?spacesByCode[code],
    ];
    final counts = {
      for (final status in MapParkingStatus.values)
        status: displayed.where((space) => space.status == status).length,
    };
    final parked = counts[MapParkingStatus.occupied]!;
    final outsideLayout = basement.occupied - basement.unassigned - parked;
    final missing = layout.slots.length - displayed.length;
    final status = switch (basement.status) {
      'CLOSED' => 'Hầm đang đóng',
      'MAINTENANCE' => 'Hầm đang bảo trì',
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            _Metric('Ô trên sơ đồ $floor', '${layout.slots.length} ô tô'),
            _Metric('Đang đỗ trên sơ đồ', '$parked xe'),
            _Metric(
              'Chưa ghi nhận xe',
              '${counts[MapParkingStatus.unrecorded]} ô',
            ),
            _Metric('Tạm ngừng', '${counts[MapParkingStatus.outOfService]} ô'),
          ],
        ),
        if (status != null ||
            basement.capacity != layout.slots.length ||
            outsideLayout > 0 ||
            basement.unassigned > 0 ||
            missing > 0)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 4,
              children: [
                if (status != null) Text(status),
                if (basement.capacity != layout.slots.length)
                  Text('Bản xem thử · Hệ thống có ${basement.capacity} ô'),
                if (outsideLayout > 0)
                  Text('$outsideLayout xe ở ô ngoài sơ đồ'),
                if (basement.unassigned > 0)
                  Text('${basement.unassigned} xe chưa gán ô'),
                if (missing > 0) Text('$missing ô chưa có dữ liệu'),
              ],
            ),
          ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth.clamp(
              700.0,
              basementMapSize.width,
            );
            return Scrollbar(
              controller: _horizontalScroll,
              thumbVisibility: constraints.maxWidth < width,
              notificationPredicate: (notice) =>
                  notice.metrics.axis == Axis.horizontal,
              child: SingleChildScrollView(
                controller: _horizontalScroll,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(bottom: 10),
                child: SizedBox(
                  width: width,
                  height: width / basementMapSize.aspectRatio,
                  child: FittedBox(
                    child: SizedBox.fromSize(
                      size: basementMapSize,
                      child: _buildMap(context, layout, spacesByCode),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 4),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 14,
          runSpacing: 8,
          children: [
            for (final status in MapParkingStatus.values)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 15,
                    height: 15,
                    decoration: _spaceStyle(status),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    status.label,
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
              ),
            const _MapKey('Xe máy', Color(0xFFACDCCC)),
            if (floor == 'B1') const _MapKey('Xe đạp', Color(0xFFF0D79E)),
            const _MapKey('Đường dốc', Color(0xFF344F72)),
            const Text(
              '→  Đường một chiều',
              style: TextStyle(color: _muted, fontSize: 12),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMap(
    BuildContext context,
    BasementLayout layout,
    Map<String, MapParkingSpace> spacesByCode,
  ) => Stack(
    fit: StackFit.expand,
    children: [
      BasementBackdrop(layout),
      for (final MapEntry(key: code, value: bounds) in layout.slots.entries)
        Positioned.fromRect(
          rect: basementPixels(bounds).deflate(0.5),
          child: _SpaceTile(
            code: code,
            space: spacesByCode[code],
            onTap: (space) => _showSpace(context, layout.floor, space),
          ),
        ),
    ],
  );

  void _showSpace(BuildContext context, String floor, MapParkingSpace space) {
    final plate = space.licensePlate;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Ô ${space.code} · Hầm $floor'),
        content: Text(
          plate == null ? space.status.label : 'Ô tô biển số $plate',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    constraints: const BoxConstraints(minWidth: 132),
    decoration: BoxDecoration(
      color: _surface,
      border: Border.all(color: _line),
      borderRadius: BorderRadius.circular(7),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: _muted, fontSize: 11)),
        Text(
          value,
          style: const TextStyle(
            color: _ink,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class _MapKey extends StatelessWidget {
  const _MapKey(this.label, this.color);

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 15,
        height: 15,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 5),
      Text(label, style: const TextStyle(color: _muted, fontSize: 12)),
    ],
  );
}

BoxDecoration _spaceStyle(MapParkingStatus? status) {
  final (fill, edge) = switch (status) {
    null => (const Color(0xFFE8ECF2), const Color(0xFFB2BDCC)),
    MapParkingStatus.unrecorded => (Colors.white, const Color(0xFF9CAEC4)),
    MapParkingStatus.occupied => (
      const Color(0xFFD5E9FF),
      const Color(0xFF3378C0),
    ),
    MapParkingStatus.outOfService => (
      const Color(0xFFFFE8C8),
      const Color(0xFFBD8436),
    ),
  };
  return BoxDecoration(
    color: fill,
    border: Border.all(color: edge),
    borderRadius: BorderRadius.circular(3),
  );
}

class _SpaceTile extends StatelessWidget {
  const _SpaceTile({
    required this.code,
    required this.space,
    required this.onTap,
  });

  final String code;
  final MapParkingSpace? space;
  final ValueChanged<MapParkingSpace> onTap;

  @override
  Widget build(BuildContext context) {
    final space = this.space;
    return Tooltip(
      message:
          '$code · ${space?.licensePlate ?? space?.status.label ?? 'Chưa có dữ liệu'}',
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: _spaceStyle(space?.status),
          child: InkWell(
            borderRadius: BorderRadius.circular(3),
            onTap: space == null ? null : () => onTap(space),
            child: Center(
              child: Text(
                code,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
