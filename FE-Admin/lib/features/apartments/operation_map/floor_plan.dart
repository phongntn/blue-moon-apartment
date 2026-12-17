import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'map_data.dart';

const mapOwnedFill = Color(0xFFDCE9FB);
const mapVacantFill = Color(0xFFFFFFFF);
const mapUnlinkedFill = Color(0xFFF1F4F7);
const mapInk = Color(0xFF263852);

const mapActive = (
  fill: Color(0xFFFFEDD5),
  border: Color(0xFFF2590C),
  ink: Color(0xFF9A3412),
);
const mapInactive = (
  fill: Color(0xFFE8EBEF),
  border: Color(0xFF788698),
  ink: Color(0xFF566272),
);
const mapAlarm = (
  fill: Color(0xFFB32636),
  border: Color(0xFF9B202F),
  ink: Colors.white,
);

const _viewBox = Rect.fromLTWH(128, 72, 544, 270);
const _apartmentColumns = [
  (154.0, 213.0),
  (213.0, 274.0),
  (274.0, 336.0),
  (336.0, 389.0),
  (415.0, 468.0),
  (468.0, 530.0),
  (530.0, 590.0),
  (590.0, 650.0),
];
final _apartmentAreas = <int, Rect>{
  for (final (index, (left, right)) in _apartmentColumns.indexed) ...{
    index + 1: Rect.fromLTRB(left, 85, right, 164),
    16 - index: Rect.fromLTRB(left, 251, right, 330),
  },
  17: const Rect.fromLTRB(213, 181, 308, 232),
  18: const Rect.fromLTRB(496, 181, 590, 232),
};

const _cameraCenters = [
  Offset(422.78, 172.84),
  Offset(401.95, 162.43),
  Offset(422.12, 241.81),
  Offset(381.13, 241.81),
  Offset(381.13, 172.84),
];
const _bellCenters = [
  Offset(318.66, 181.95),
  Offset(485.24, 181.95),
  Offset(485.24, 228.8),
  Offset(318.66, 228.8),
];

class FloorPlan extends StatelessWidget {
  const FloorPlan({
    super.key,
    required this.floor,
    required this.onApartmentTap,
    required this.onDeviceTap,
  });

  final MapFloor floor;
  final ValueChanged<MapApartment> onApartmentTap;
  final ValueChanged<MapDevice> onDeviceTap;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 836 / 415,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scaleX = constraints.maxWidth / _viewBox.width;
          final scaleY = constraints.maxHeight / _viewBox.height;
          Rect position(Rect rect) => Rect.fromLTWH(
            (rect.left - _viewBox.left) * scaleX,
            (rect.top - _viewBox.top) * scaleY,
            rect.width * scaleX,
            rect.height * scaleY,
          );

          return Stack(
            fit: StackFit.expand,
            children: [
              SvgPicture(
                SvgAssetLoader(
                  'assets/operation-map-a5.svg',
                  colorMapper: _RoomColors(floor),
                ),
                fit: BoxFit.fill,
                excludeFromSemantics: true,
              ),
              for (final entry in _apartmentAreas.entries)
                Positioned.fromRect(
                  rect: position(entry.value),
                  child: _apartmentButton(entry.key, scaleX),
                ),
              for (var i = 0; i < 6; i++)
                Positioned.fromRect(
                  rect: position(
                    Rect.fromLTWH(
                      i < 3 ? 368 : 418,
                      184 + 17.0 * (i % 3),
                      17,
                      11,
                    ),
                  ),
                  child: _deviceButton(MapDeviceType.elevator, i + 1, scaleX),
                ),
              for (final (i, center) in _cameraCenters.indexed)
                Positioned.fromRect(
                  rect: position(
                    Rect.fromCenter(center: center, width: 15, height: 15),
                  ),
                  child: _deviceButton(MapDeviceType.camera, i + 1, scaleX),
                ),
              for (final (i, center) in _bellCenters.indexed)
                Positioned.fromRect(
                  rect: position(
                    Rect.fromCenter(center: center, width: 15, height: 15),
                  ),
                  child: _deviceButton(MapDeviceType.bell, i + 1, scaleX),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _apartmentButton(int slot, double scale) {
    final apartment = floor.apartments[slot];
    final label = mapNumber(slot);
    final message = apartment == null
        ? 'Căn $label\nChưa có dữ liệu'
        : 'Căn ${apartment.summary.apartmentNumber} · ${apartment.summary.area} m²\nChủ nhà · ${apartment.ownerLabel}';
    return _MapTarget(
      message: message,
      onTap: apartment == null ? null : () => onApartmentTap(apartment),
      child: Center(
        child: Text(
          label,
          style: TextStyle(
            color: apartment == null ? const Color(0xFF617287) : mapInk,
            fontSize: (9.7 * scale).clamp(10, 17).toDouble(),
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _deviceButton(MapDeviceType type, int slot, double scale) {
    final device = floor.devices[(type, slot)];
    final style = device?.fireEvent != null
        ? mapAlarm
        : device?.status == 'OPERATIONAL'
        ? mapActive
        : mapInactive;
    final elevator = type == MapDeviceType.elevator;
    final status = device?.statusLabel ?? 'Chưa có dữ liệu';
    final message = device == null
        ? '${type.label} ${mapNumber(slot)}\n$status'
        : '${device.name} · ${device.code}\n$status';
    return _MapTarget(
      message: message,
      onTap: device == null ? null : () => onDeviceTap(device),
      radius: elevator ? 1.1 * scale : 3.5 * scale,
      child: Container(
        decoration: BoxDecoration(
          color: style.fill,
          border: Border.all(
            color: style.border,
            width: (0.65 * scale).clamp(0.7, 1.4).toDouble(),
          ),
          borderRadius: BorderRadius.circular(
            elevator ? 1.1 * scale : 3.5 * scale,
          ),
        ),
        child: Padding(
          padding: EdgeInsets.all((elevator ? 1.5 : 2.4) * scale),
          child: RotatedBox(
            quarterTurns: type == MapDeviceType.camera && slot == 2 ? 1 : 0,
            child: Transform.flip(
              flipX: type == MapDeviceType.camera && slot >= 4,
              child: MapDeviceIcon(type, color: style.ink),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoomColors extends ColorMapper {
  _RoomColors(MapFloor floor)
    : _rooms = Map.unmodifiable({
        for (var position = 1; position <= 18; position++)
          mapNumber(position): _fill(
            floor.apartments[position >= 9 && position <= 16
                ? 25 - position
                : position],
          ),
      });

  final Map<String, Color> _rooms;

  static Color _fill(MapApartment? apartment) => apartment == null
      ? mapUnlinkedFill
      : apartment.ownerName == null
      ? mapVacantFill
      : mapOwnedFill;

  @override
  Color substitute(
    String? id,
    String elementName,
    String attributeName,
    Color color,
  ) {
    if (attributeName == 'fill' && id != null && id.startsWith('can-')) {
      return _rooms[id.substring(4, 6)] ?? color;
    }
    return color;
  }
}

class _MapTarget extends StatelessWidget {
  const _MapTarget({
    required this.message,
    required this.child,
    this.onTap,
    this.radius = 0,
  });

  final String message;
  final Widget child;
  final VoidCallback? onTap;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final tooltip = Tooltip(
      message: message,
      preferBelow: false,
      waitDuration: const Duration(milliseconds: 160),
      textStyle: const TextStyle(
        color: Colors.white,
        fontSize: 12,
        height: 1.35,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: mapInk,
        borderRadius: BorderRadius.circular(7),
      ),
      child: child,
    );
    if (onTap == null) return tooltip;
    final border = BorderRadius.circular(radius);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: border,
        mouseCursor: SystemMouseCursors.click,
        overlayColor: const WidgetStatePropertyAll(Color(0x15235AC6)),
        onTap: onTap,
        child: tooltip,
      ),
    );
  }
}

class MapDeviceIcon extends StatelessWidget {
  const MapDeviceIcon(this.type, {super.key, this.color = mapInk});

  final MapDeviceType type;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final path = switch (type) {
      MapDeviceType.elevator => '<path d="M1 2l22 14M23 2L1 16"/>',
      MapDeviceType.camera => '<path d="M16 13l5.2 3.4a.5.5 0 0 0 .8-.4V8a.5.5 0 0 0-.8-.4L16 11"/><rect x="2" y="6" width="14" height="12" rx="2"/>',
      MapDeviceType.bell => '<path d="M10 20a2 2 0 0 0 4 0"/><path d="M3.3 15.3C4.6 14 6 12.5 6 8a6 6 0 0 1 12 0c0 4.5 1.4 6 2.7 7.3A1 1 0 0 1 20 17H4a1 1 0 0 1-.7-1.7z"/>',
    };
    final viewBox = type == MapDeviceType.elevator ? '0 0 24 18' : '0 0 24 24';
    return SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="$viewBox"><g fill="none" stroke="#000" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">$path</g></svg>',
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      excludeFromSemantics: true,
    );
  }
}
