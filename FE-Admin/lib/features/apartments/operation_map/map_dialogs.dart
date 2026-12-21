import 'package:material_ui/material_ui.dart';

import '../../../core/api_client.dart';
import '../../utilities/utility_models.dart';
import '../apartment_models.dart';
import 'floor_plan.dart';
import 'map_data.dart';

class ApartmentMapDialog extends StatefulWidget {
  const ApartmentMapDialog({
    super.key,
    required this.api,
    required this.apartment,
  });

  final ApiClient api;
  final MapApartment apartment;

  @override
  State<ApartmentMapDialog> createState() => _ApartmentMapDialogState();
}

class _ApartmentMapDialogState extends State<ApartmentMapDialog> {
  late Future<({List<Resident> residents, Map<String, UtilityReading> meters})>
  _details;

  @override
  void initState() {
    super.initState();
    _details = _loadDetails();
  }

  Future<({List<Resident> residents, Map<String, UtilityReading> meters})>
  _loadDetails() async {
    final path = '/apartments/${widget.apartment.summary.id}';
    final result = await Future.wait([
      widget.api.get('$path/residencies?scope=current'),
      widget.api.get('$path/utility-readings'),
    ]);
    final residents = <Resident>[];
    for (final row
        in (result[0]['data'] as List).cast<Map<String, dynamic>>()) {
      final residency = ResidencyItem.fromJson(row);
      final person = residency.resident;
      if (residency.residencyType.trim().toUpperCase() == 'PERMANENT' &&
          person != null) {
        residents.add(person);
      }
    }
    final meters = <String, UtilityReading>{};
    for (final row
        in (result[1]['data'] as List).cast<Map<String, dynamic>>()) {
      final meter = UtilityReading.fromJson(row);
      final latest = meters[meter.utilityType];
      if (latest == null || meter.period.compareTo(latest.period) > 0) {
        meters[meter.utilityType] = meter;
      }
    }
    return (residents: residents, meters: meters);
  }

  String _meterLabel(UtilityReading? meter) {
    if (meter == null) return 'Chưa có chỉ số';
    final digits = meter.currentReading.replaceFirst(RegExp(r'\.?0+$'), '');
    final value = meter.currentReading.contains('.')
        ? digits.replaceAll('.', ',')
        : meter.currentReading;
    final unit = meter.unit == 'm3' ? 'm³' : meter.unit;
    final period = meter.period.split('-').reversed.join('/');
    return '$value $unit · Kỳ $period';
  }

  @override
  Widget build(BuildContext context) {
    final apartment = widget.apartment.summary;
    return _MapDialog(
      title: 'Căn ${apartment.apartmentNumber}',
      category: 'Căn hộ',
      subtitle:
          'Tầng ${mapNumber(apartment.floorNumber)} · ${apartment.area} m²',
      children: [
        _DetailRow('Chủ nhà', widget.apartment.ownerLabel),
        FutureBuilder(
          future: _details,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final data = snapshot.data;
            if (data == null) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    snapshot.error is ApiException
                        ? (snapshot.error as ApiException).message
                        : 'Không tải được cư trú và chỉ số công tơ.',
                  ),
                  TextButton(
                    onPressed: () => setState(() => _details = _loadDetails()),
                    child: const Text('Thử lại'),
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _DetailRow(
                  'Số người thường trú',
                  '${data.residents.length} người',
                ),
                _DetailBox(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Danh sách người thường trú',
                        style: _labelStyle,
                      ),
                      const SizedBox(height: 6),
                      if (data.residents.isEmpty)
                        const Text(
                          'Chưa ghi nhận người thường trú',
                          style: _valueStyle,
                        ),
                      for (final resident in data.residents)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Text(
                            '• ${resident.fullName}',
                            style: _valueStyle,
                          ),
                        ),
                    ],
                  ),
                ),
                _DetailRow(
                  'Công tơ điện',
                  _meterLabel(data.meters['ELECTRICITY']),
                ),
                _DetailRow('Công tơ nước', _meterLabel(data.meters['WATER'])),
              ],
            );
          },
        ),
      ],
    );
  }
}

class DeviceMapDialog extends StatelessWidget {
  const DeviceMapDialog({super.key, required this.device});

  final MapDevice device;

  @override
  Widget build(BuildContext context) {
    final event = device.fireEvent;
    final status = event != null
        ? mapAlarm
        : device.status == 'OPERATIONAL'
        ? mapActive
        : mapInactive;
    return _MapDialog(
      title: device.name,
      category: device.type.label,
      subtitle: '${device.code} · ${device.location}',
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: status.fill,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              child: Text(
                device.statusLabel,
                style: TextStyle(
                  color: status.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (event != null) ...[
          _DetailRow('Mã sự kiện', event.reference),
          _DetailRow('Phát hiện lúc', _dateTimeLabel(event.detectedAt)),
          _DetailRow('Trạng thái thiết bị', device.operatingStatus),
        ],
        _DetailRow(
          'Ngày lắp đặt',
          _dateTimeLabel(device.installedOn, dateOnly: true),
        ),
        _DetailRow(
          'Cập nhật trạng thái',
          _dateTimeLabel(device.statusChangedAt),
        ),
        if (device.statusNote case final String note)
          _DetailRow('Ghi chú', note),
        if (device.type == MapDeviceType.bell && event == null)
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.local_fire_department_outlined),
            label: const Text('Mô phỏng báo cháy'),
          ),
      ],
    );
  }
}

const _labelStyle = TextStyle(
  fontSize: 12,
  color: mapInk,
  fontWeight: FontWeight.w600,
);
const _valueStyle = TextStyle(fontSize: 13, color: Color(0xFF4B5E74));

class _MapDialog extends StatelessWidget {
  const _MapDialog({
    required this.title,
    required this.category,
    required this.subtitle,
    required this.children,
  });

  final String title;
  final String category;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          category.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF235AC6),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 23,
                            color: mapInk,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(subtitle, style: _valueStyle),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
              const Divider(height: 25, color: Color(0xFFD5DEEA)),
              ...children,
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Đóng'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return _DetailBox(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 4, child: Text(label, style: _labelStyle)),
          const SizedBox(width: 8),
          Expanded(flex: 6, child: Text(value, style: _valueStyle)),
        ],
      ),
    );
  }
}

class _DetailBox extends StatelessWidget {
  const _DetailBox({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F6FA),
        border: Border.all(color: const Color(0xFFD9E2EC)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: child,
    );
  }
}

String _dateTimeLabel(String? value, {bool dateOnly = false}) {
  final parsed = DateTime.tryParse(value ?? '');
  if (parsed == null) return 'Chưa có dữ liệu';
  final date = parsed.toLocal();
  final day = '${mapNumber(date.day)}/${mapNumber(date.month)}/${date.year}';
  return dateOnly
      ? day
      : '$day · ${mapNumber(date.hour)}:${mapNumber(date.minute)}';
}
