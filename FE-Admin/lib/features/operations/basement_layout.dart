import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

const basementMapSize = Size(900, 900 * 352 / 643.5);
const _length = 77.0;
const _depth = 55.0;
const _normalRoad = Color(0xFFE7ECF3);
const _roadInk = Color(0xFF476489);
const _core = Rect.fromLTWH(30, 22.5, 17, 10);

Rect basementPixels(Rect rect) => Rect.fromLTWH(
  rect.left * basementMapSize.width / _length,
  rect.top * basementMapSize.height / _depth,
  rect.width * basementMapSize.width / _length,
  rect.height * basementMapSize.height / _depth,
);

class BasementLayout {
  BasementLayout(this.floor) {
    _row(0.5, 8.5, 16, sideways: true);
    _row(5.75, 49.5, 25, postInterval: 4);
    _row(
      71.5,
      floor == 'B3' ? 14.5 : 8.5,
      floor == 'B3' ? 13 : 16,
      sideways: true,
      reverse: true,
    );
    _row(11.5, 38.5, 21);
  }

  final String floor;
  final slots = <String, Rect>{};
  final pillars = <Rect>[];

  void _row(
    double x,
    double y,
    int count, {
    bool sideways = false,
    bool reverse = false,
    int postInterval = 6,
  }) {
    Rect bounds(double along, double across, double width, double height) =>
        sideways
        ? Rect.fromLTWH(x + across, y + along, height, width)
        : Rect.fromLTWH(x + along, y + across, width, height);
    var position = 0.0;
    final row = <Rect>[];
    for (var i = 0; i < count; i++) {
      if (i > 0 && i % postInterval == 0) {
        pillars
          ..add(bounds(position, 0, 0.5, 0.5))
          ..add(bounds(position, 4.5, 0.5, 0.5));
        position += 0.5;
      }
      row.add(bounds(position, 0, 2.5, 5));
      position += 2.5;
    }
    for (final rect in reverse ? row.reversed : row) {
      final code = (slots.length + 1).toString().padLeft(2, '0');
      slots['C$code'] = rect;
    }
  }
}

typedef _Road = ({Rect bounds, Offset direction, bool crossing});
typedef _ParkingZone = ({Rect bounds, int rows, bool bicycle});

class BasementBackdrop extends StatelessWidget {
  const BasementBackdrop(this.layout, {super.key});

  final BasementLayout layout;

  @override
  Widget build(BuildContext context) {
    final floor = layout.floor;
    final first = floor == 'B1';
    final last = floor == 'B3';
    const east = Offset(1, 0), west = Offset(-1, 0);
    const north = Offset(0, -1), south = Offset(0, 1);
    final roads = <_Road>[
      (
        bounds: Rect.fromLTWH(5.5, 8.5, last ? 71 : 66, 6),
        direction: east,
        crossing: true,
      ),
      (
        bounds: const Rect.fromLTWH(5.5, 32.5, 66, 6),
        direction: west,
        crossing: true,
      ),
      (
        bounds: const Rect.fromLTWH(5.5, 43.5, 66, 6),
        direction: east,
        crossing: true,
      ),
      (
        bounds: const Rect.fromLTWH(5.5, 14.5, 6, 18),
        direction: north,
        crossing: false,
      ),
      (
        bounds: const Rect.fromLTWH(65.5, 14.5, 6, 18),
        direction: south,
        crossing: false,
      ),
      (
        bounds: const Rect.fromLTWH(5.5, 38.5, 6, 5),
        direction: south,
        crossing: false,
      ),
      (
        bounds: const Rect.fromLTWH(65.5, 38.5, 6, 5),
        direction: north,
        crossing: false,
      ),
    ];
    final parking = <_ParkingZone>[
      for (final x in [11.5, first ? 53.5 : 47.5])
        (
          bounds: Rect.fromLTWH(x, 14.5, first ? 12 : 18, 18),
          rows: first ? 2 : 3,
          bicycle: false,
        ),
      if (first)
        for (final x in [23.5, 47.5])
          (bounds: Rect.fromLTWH(x, 14.5, 6, 18), rows: 1, bicycle: true),
    ];
    return Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(painter: _PlanPainter(roads, parking, layout.pillars)),
        if (first) ...[
          const _Ramp(0.5, 'Ra mặt đất', 'Vào hầm B1', surface: true),
          const _Ramp(26.5, 'Lên B1 từ B2', 'Xuống B2 từ B1'),
          const _RampJoin(16.5, 5),
          const _RampJoin(21.5, 5),
          const _MapLabel(Rect.fromLTWH(42.5, 0.5, 16, 8), 'Phòng điều hành'),
          const _MapLabel(Rect.fromLTWH(58.5, 0.5, 18, 8), 'Thông gió'),
        ] else ...[
          const _MapLabel(Rect.fromLTWH(0.5, 0.5, 26, 8), 'Phòng điện'),
          if (last) ...[
            const _MapLabel(Rect.fromLTWH(26.5, 0.5, 16, 8), 'Bể nước'),
            const _MapLabel(Rect.fromLTWH(42.5, 0.5, 10, 8), 'Phòng bơm'),
            const _RampJoin(68.5, 8),
          ] else ...[
            const _Ramp(26.5, 'Lên B1 từ B2', 'Xuống B2 từ B1'),
            const _RampJoin(42.5, 5),
            const _RampJoin(47.5, 5),
            const _MapLabel(Rect.fromLTWH(68.5, 0.5, 8, 8), 'Phòng bơm'),
          ],
          const _Ramp(52.5, 'Lên B2 từ B3', 'Xuống B3 từ B2'),
        ],
        for (final zone in parking)
          _MapLabel(
            Rect.fromCenter(
              center: zone.bounds.center,
              width: zone.bicycle ? 5.5 : 9,
              height: 4.3,
            ),
            zone.bicycle ? 'Xe đạp' : 'Xe máy',
            fill: zone.bicycle
                ? const Color(0xFFFFFBF0)
                : const Color(0xFFF5FFFB),
            border: zone.bicycle
                ? const Color(0xFFD5AF65)
                : const Color(0xFF78B7A7),
            ink: zone.bicycle
                ? const Color(0xFF855117)
                : const Color(0xFF175C52),
            radius: 5,
          ),
        const _MapLabel(
          Rect.fromLTWH(30, 19.5, 17, 2.6),
          'Sảnh thang máy',
          fill: Colors.transparent,
          border: Colors.transparent,
          ink: Color(0xFF515151),
        ),
        Positioned.fromRect(
          rect: basementPixels(_core).deflate(3),
          child: SvgPicture.asset('assets/basement-lift-core.svg'),
        ),
      ],
    );
  }
}

class _MapLabel extends StatelessWidget {
  const _MapLabel(
    this.bounds,
    this.label, {
    this.fill = const Color(0xFFE1E6ED),
    this.border = const Color(0xFFC0CEDC),
    this.ink = const Color(0xFF43576D),
    this.radius = 0,
  });

  final Rect bounds;
  final String label;
  final Color fill;
  final Color border;
  final Color ink;
  final double radius;

  @override
  Widget build(BuildContext context) => Positioned.fromRect(
    rect: basementPixels(bounds),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Center(
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: ink,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ),
  );
}

class _Ramp extends StatelessWidget {
  const _Ramp(this.x, this.up, this.down, {this.surface = false});

  final double x;
  final String up;
  final String down;
  final bool surface;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      _MapLabel(
        Rect.fromLTWH(x, 0.5, 16, 4),
        '←  $up',
        fill: surface ? const Color(0xFF9C471E) : const Color(0xFF344F72),
        border: Colors.transparent,
        ink: Colors.white,
      ),
      _MapLabel(
        Rect.fromLTWH(x, 4.5, 16, 4),
        '→  $down',
        fill: surface ? const Color(0xFF08675B) : const Color(0xFF344F72),
        border: Colors.transparent,
        ink: Colors.white,
      ),
    ],
  );
}

class _RampJoin extends StatelessWidget {
  const _RampJoin(this.x, this.width);

  final double x;
  final double width;

  @override
  Widget build(BuildContext context) => _MapLabel(
    Rect.fromLTWH(x, 0.5, width, 8),
    '↓   ↑',
    fill: _normalRoad,
    border: const Color(0xFFBAC9DA),
    ink: _roadInk,
  );
}

class _PlanPainter extends CustomPainter {
  _PlanPainter(this.roads, this.parking, this.pillars);

  final List<_Road> roads;
  final List<_ParkingZone> parking;
  final List<Rect> pillars;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint();
    final bounds = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(6),
    );
    canvas.drawRRect(bounds, fill..color = const Color(0xFFF6F8FC));
    canvas.drawRRect(
      bounds.deflate(1.5),
      Paint()
        ..color = const Color(0xFF94A3B8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    for (final road in roads) {
      final box = basementPixels(road.bounds);
      canvas.drawRect(box, fill..color = _normalRoad);
      for (final fraction in road.crossing ? [0.25, 0.75] : [0.5]) {
        _arrow(
          canvas,
          Offset(box.left + box.width * fraction, box.center.dy),
          road.direction,
        );
      }
    }
    canvas.drawRect(
      basementPixels(_core),
      fill..color = const Color(0xFFE8E8E8),
    );
    for (final zone in parking) {
      final box = basementPixels(zone.bounds);
      canvas.drawRect(
        box,
        fill
          ..color = zone.bicycle
              ? const Color(0xFFF9ECCD)
              : const Color(0xFFE5F5F0),
      );
      canvas.drawRect(
        box,
        Paint()
          ..color = zone.bicycle
              ? const Color(0xFFD5AF65)
              : const Color(0xFF78B7A7)
          ..style = PaintingStyle.stroke,
      );
      for (var i = 0; i < zone.rows; i++) {
        for (final offset in [0.25, 4.25]) {
          final rack = basementPixels(
            Rect.fromLTWH(
              zone.bounds.left + 6 * i + offset,
              zone.bounds.top + 2.5,
              1.5,
              13,
            ),
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(rack, const Radius.circular(3)),
            fill
              ..color = zone.bicycle
                  ? const Color(0xFFF0D79E)
                  : const Color(0xFFACDCCC),
          );
        }
      }
    }
    for (final pillar in pillars) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          basementPixels(pillar),
          const Radius.circular(1),
        ),
        fill..color = const Color(0xFF7386A0),
      );
    }
  }

  void _arrow(Canvas canvas, Offset center, Offset direction) {
    final head = center + direction * 10;
    final base = head - direction * 5;
    final normal = Offset(-direction.dy, direction.dx) * 4;
    final path = Path()
      ..moveTo((center - direction * 10).dx, (center - direction * 10).dy)
      ..lineTo(head.dx, head.dy)
      ..moveTo((base + normal).dx, (base + normal).dy)
      ..lineTo(head.dx, head.dy)
      ..lineTo((base - normal).dx, (base - normal).dy);
    canvas.drawPath(
      path,
      Paint()
        ..color = _roadInk
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_PlanPainter oldDelegate) => true;
}
