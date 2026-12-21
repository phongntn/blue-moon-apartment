import 'package:material_ui/material_ui.dart';
import 'package:fire_alert_ui/fire_alert_ui.dart';
import 'package:flutter/foundation.dart';

import '../../../core/api_client.dart';
import 'floor_plan.dart';
import 'map_data.dart';
import 'map_dialogs.dart';

class OperationMapView extends StatefulWidget {
  const OperationMapView({super.key, required this.apiClient});

  final ApiClient apiClient;

  @override
  State<OperationMapView> createState() => _OperationMapViewState();
}

class _OperationMapViewState extends State<OperationMapView> {
  static const _firstFloor = 6;
  static const _lastFloor = 25;
  final _floorScroll = ScrollController();
  int _floor = _firstFloor;
  late Future<MapFloor> _floorData;
  Set<String>? _activeFireIds;

  @override
  void initState() {
    super.initState();
    _floorData = _loadFloor(_floor);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final activeIds = FireAlertScope.activeIdsOf(context);
    if (_activeFireIds != null && !setEquals(activeIds, _activeFireIds)) {
      _floorData = _loadFloor(_floor);
    }
    _activeFireIds = activeIds;
  }

  @override
  void dispose() {
    _floorScroll.dispose();
    super.dispose();
  }

  Future<MapFloor> _loadFloor(int floor) async {
    final response = await widget.apiClient.get(
      '/operation-map/floors/$floor/layout',
    );
    return MapFloor.fromJson(response['data'] as Map<String, dynamic>);
  }

  void _selectFloor(int floor) {
    setState(() {
      _floor = floor;
      _floorData = _loadFloor(floor);
    });
  }

  Future<void> _openDevice(MapDevice device) async {
    final simulate = await showDialog<bool>(
      context: context,
      builder: (_) => DeviceMapDialog(device: device),
    );
    if (simulate != true || !mounted) return;
    try {
      await widget.apiClient.post(
        '/fire-alerts/simulate',
        body: {'facilityCode': device.code},
      );
      if (mounted) _selectFloor(_floor);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không thể tạo sự kiện báo cháy mô phỏng.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 690;
        final floorChooser = _buildFloors(horizontal: compact);
        final map = _buildPanel();
        if (compact) {
          return Column(
            children: [
              SizedBox(height: 56, child: floorChooser),
              const SizedBox(height: 12),
              Expanded(child: map),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 110, child: floorChooser),
            const SizedBox(width: 18),
            Expanded(child: map),
          ],
        );
      },
    );
  }

  Widget _buildFloors({required bool horizontal}) {
    final floors = Scrollbar(
      controller: _floorScroll,
      thumbVisibility: true,
      child: ListView.separated(
        controller: _floorScroll,
        scrollDirection: horizontal ? Axis.horizontal : Axis.vertical,
        padding: const EdgeInsets.all(8),
        itemCount: _lastFloor - _firstFloor + 1,
        separatorBuilder: (_, _) => SizedBox(
          width: horizontal ? 6 : null,
          height: horizontal ? null : 6,
        ),
        itemBuilder: (context, index) {
          final floor = index + _firstFloor;
          final selected = _floor == floor;
          return Semantics(
            selected: selected,
            child: OutlinedButton(
              onPressed: selected ? null : () => _selectFloor(floor),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(80, 38),
                backgroundColor: const Color(0xFFF2F5F9),
                disabledBackgroundColor: const Color(0xFFEAF2FF),
                foregroundColor: mapInk,
                disabledForegroundColor: const Color(0xFF235AC6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(7),
                ),
                side: BorderSide(
                  color: selected ? const Color(0xFF9CBAF6) : _line,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
              child: Text('Tầng ${mapNumber(floor)}'),
            ),
          );
        },
      ),
    );
    return _Panel(
      child: horizontal
          ? floors
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(12, 12, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tầng',
                        style: TextStyle(
                          color: mapInk,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Cuộn để chọn',
                        style: TextStyle(color: _muted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: _line),
                Expanded(child: floors),
                const Divider(height: 1, color: _line),
                const Padding(
                  padding: EdgeInsets.all(11),
                  child: Text(
                    'Tầng 06–25',
                    style: TextStyle(
                      color: _muted,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildPanel() {
    return _Panel(
      child: FutureBuilder<MapFloor>(
        future: _floorData,
        builder: (context, snapshot) {
          final loading = snapshot.connectionState != ConnectionState.done;
          final data = loading ? null : snapshot.data;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Mặt bằng chung cư',
                            style: TextStyle(
                              color: mapInk,
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Tầng ${mapNumber(_floor)}',
                            style: const TextStyle(
                              color: Color(0xFF235AC6),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Flexible(
                      child: Text(
                        'Rê chuột để xem nhanh · Bấm để xem chi tiết',
                        textAlign: TextAlign.end,
                        style: TextStyle(color: _muted, fontSize: 11),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Làm mới bản đồ',
                      onPressed: loading ? null : () => _selectFloor(_floor),
                      icon: const Icon(Icons.refresh, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 11),
                if (data != null) ...[
                  FloorPlan(
                    floor: data,
                    onApartmentTap: (apartment) => showDialog<void>(
                      context: context,
                      builder: (_) => ApartmentMapDialog(
                        api: widget.apiClient,
                        apartment: apartment,
                      ),
                    ),
                    onDeviceTap: _openDevice,
                  ),
                  const Divider(height: 26, color: _line),
                  const _MapLegend(),
                  if (data.apartments.length < 18 || data.devices.length < 15)
                    Padding(
                      padding: const EdgeInsets.only(top: 9),
                      child: Text(
                        'Đã liên kết ${data.apartments.length}/18 căn hộ và ${data.devices.length}/15 thiết bị.',
                        style: const TextStyle(color: _muted, fontSize: 11),
                      ),
                    ),
                ] else
                  AspectRatio(
                    aspectRatio: 836 / 415,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F7FA),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: loading
                            ? const CircularProgressIndicator()
                            : Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      snapshot.error is ApiException
                                          ? (snapshot.error as ApiException)
                                                .message
                                          : 'Không tải được bản đồ cho tầng này.',
                                      textAlign: TextAlign.center,
                                    ),
                                    TextButton(
                                      onPressed: () => _selectFloor(_floor),
                                      child: const Text('Thử lại'),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

const _line = Color(0xFFD5DEEA);
const _muted = Color(0xFF50647B);

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: const BorderSide(color: _line),
    ),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}

class _MapLegend extends StatelessWidget {
  const _MapLegend();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Wrap(
        spacing: 9,
        runSpacing: 7,
        children: [
          _LegendChip(
            'Chưa có chủ',
            fill: mapVacantFill,
            border: Color(0xFF94A3B8),
          ),
          _LegendChip(
            'Đã có chủ',
            fill: mapOwnedFill,
            border: Color(0xFF5278A9),
          ),
          _LegendChip(
            'Căn chưa liên kết',
            fill: mapUnlinkedFill,
            border: _line,
          ),
          _DeviceLegend(MapDeviceType.elevator),
          _DeviceLegend(MapDeviceType.camera),
          _DeviceLegend(MapDeviceType.bell),
        ],
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 9,
        runSpacing: 7,
        children: [
          _LegendChip(
            'Hoạt động',
            fill: mapActive.fill,
            border: mapActive.border,
            ink: mapActive.ink,
          ),
          _LegendChip(
            'Gián đoạn vận hành',
            fill: mapInactive.fill,
            border: mapInactive.border,
            ink: mapInactive.ink,
          ),
          _LegendChip(
            'Báo cháy',
            fill: mapAlarm.fill,
            border: mapAlarm.border,
            ink: mapAlarm.ink,
          ),
        ],
      ),
    ],
  );
}

class _DeviceLegend extends StatelessWidget {
  const _DeviceLegend(this.type);

  final MapDeviceType type;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(width: 16, height: 16, child: MapDeviceIcon(type)),
      const SizedBox(width: 4),
      Text(type.label, style: const TextStyle(color: _muted, fontSize: 11)),
    ],
  );
}

class _LegendChip extends StatelessWidget {
  const _LegendChip(
    this.label, {
    required this.fill,
    required this.border,
    this.ink = mapInk,
  });

  final String label;
  final Color fill;
  final Color border;
  final Color ink;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: fill,
      border: Border.all(color: border),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      label,
      style: TextStyle(color: ink, fontSize: 10, fontWeight: FontWeight.w600),
    ),
  );
}
