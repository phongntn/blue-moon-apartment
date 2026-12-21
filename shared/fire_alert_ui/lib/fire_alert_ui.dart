import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

class FireAlert {
  const FireAlert({
    required this.id,
    required this.eventReference,
    required this.sourceReference,
    required this.location,
    required this.detectedAt,
    required this.isSimulated,
    required this.title,
    required this.message,
  });

  final String id;
  final String eventReference;
  final String sourceReference;
  final String location;
  final DateTime detectedAt;
  final bool isSimulated;
  final String title;
  final String message;

  factory FireAlert.fromJson(Map<String, dynamic> json) => FireAlert(
    id: json['id'].toString(),
    eventReference: json['eventReference'] as String,
    sourceReference: json['sourceReference'] as String,
    location: json['location'] as String,
    detectedAt: DateTime.parse(json['detectedAt'] as String),
    isSimulated: json['isSimulated'] as bool,
    title: json['title'] as String,
    message: json['message'] as String,
  );
}

class FireAlertScope extends InheritedWidget {
  const FireAlertScope({
    super.key,
    required this.activeIds,
    required super.child,
  });

  final Set<String> activeIds;

  static Set<String>? activeIdsOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FireAlertScope>()?.activeIds;

  @override
  bool updateShouldNotify(FireAlertScope oldWidget) =>
      !setEquals(activeIds, oldWidget.activeIds);
}

/// An application-level overlay, independent of the currently open route.
class FireAlertOverlay extends StatefulWidget {
  const FireAlertOverlay({
    super.key,
    required this.child,
    required this.sessionChanges,
    required this.sessionKey,
    required this.loadAlerts,
    this.resolveAlert,
    this.refreshInterval = const Duration(seconds: 3),
  });

  final Widget child;
  final Listenable sessionChanges;
  final String? Function() sessionKey;
  final Future<List<FireAlert>> Function() loadAlerts;
  final Future<void> Function(String id)? resolveAlert;
  final Duration refreshInterval;

  @override
  State<FireAlertOverlay> createState() => _FireAlertOverlayState();
}

class _FireAlertOverlayState extends State<FireAlertOverlay>
    with WidgetsBindingObserver {
  Timer? _timer;
  String? _sessionId;
  int _request = 0;
  bool _fetching = false;
  bool _foreground = true;
  bool _showPopup = false;
  bool _connectionLost = false;
  List<FireAlert> _alerts = const [];
  final _acknowledged = <String>{};
  String? _confirmId;
  String? _resolvingId;
  String? _actionError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.sessionChanges.addListener(_sessionChanged);
    _sessionChanged();
  }

  @override
  void didUpdateWidget(FireAlertOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sessionChanges != widget.sessionChanges) {
      oldWidget.sessionChanges.removeListener(_sessionChanged);
      widget.sessionChanges.addListener(_sessionChanged);
      _resetSession();
    } else {
      _sessionChanged();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) return;
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      _startPolling();
    } else {
      _stopPolling();
    }
  }

  @override
  void dispose() {
    _stopPolling();
    ++_request;
    widget.sessionChanges.removeListener(_sessionChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _sessionChanged() {
    if (widget.sessionKey() == _sessionId) return;
    _resetSession();
  }

  void _resetSession() {
    _stopPolling();
    ++_request;
    _fetching = false;
    _sessionId = widget.sessionKey();
    setState(() {
      _alerts = const [];
      _acknowledged.clear();
      _showPopup = false;
      _connectionLost = false;
      _confirmId = null;
      _resolvingId = null;
      _actionError = null;
    });
    _startPolling();
  }

  void _startPolling() {
    if (_timer != null || !_foreground || _sessionId == null) return;
    unawaited(_poll());
    _timer = Timer.periodic(widget.refreshInterval, (_) => unawaited(_poll()));
  }

  void _stopPolling() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _poll() async {
    if (_sessionId == null ||
        !_foreground ||
        _fetching ||
        _resolvingId != null) {
      return;
    }
    final request = ++_request;
    _fetching = true;
    try {
      final alerts = await widget.loadAlerts();
      if (!mounted || request != _request) return;
      final ids = alerts.map((alert) => alert.id).toSet();
      setState(() {
        _connectionLost = false;
        _alerts = alerts;
        _acknowledged.retainAll(ids);
        if (_confirmId != null && !ids.contains(_confirmId)) _confirmId = null;
        if (alerts.isEmpty) {
          _showPopup = false;
          _actionError = null;
        } else if (alerts.any((alert) => !_acknowledged.contains(alert.id))) {
          _showPopup = true;
        }
      });
    } catch (_) {
      // A failed refresh must not clear a known, active warning.
      if (mounted && request == _request && _alerts.isNotEmpty) {
        setState(() => _connectionLost = true);
      }
    } finally {
      if (request == _request) _fetching = false;
    }
  }

  void _acknowledge() {
    setState(() {
      _acknowledged.addAll(_alerts.map((alert) => alert.id));
      _showPopup = false;
      _confirmId = null;
    });
  }

  Future<void> _resolve(String id) async {
    final resolve = widget.resolveAlert;
    if (resolve == null || _resolvingId != null) return;
    final sessionId = _sessionId;
    final request = ++_request;
    _fetching = false;
    setState(() {
      _resolvingId = id;
      _confirmId = null;
      _actionError = null;
    });
    try {
      await resolve(id);
      if (!mounted || _sessionId != sessionId || _request != request) return;
      setState(() {
        _alerts = _alerts.where((alert) => alert.id != id).toList();
        _acknowledged.remove(id);
        if (_alerts.isEmpty) _showPopup = false;
      });
    } catch (_) {
      if (mounted && _sessionId == sessionId && _request == request) {
        setState(
          () => _actionError = 'Không thể tắt cảnh báo. Vui lòng thử lại.',
        );
      }
    } finally {
      if (mounted && _sessionId == sessionId && _request == request) {
        setState(() => _resolvingId = null);
        unawaited(_poll());
      }
    }
  }

  String get _heading => _alerts.every((alert) => alert.isSimulated)
      ? 'Cảnh báo cháy mô phỏng'
      : 'Cảnh báo cháy';

  @override
  Widget build(BuildContext context) {
    return FireAlertScope(
      activeIds: _alerts.map((alert) => alert.id).toSet(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(excluding: _showPopup, child: widget.child),
          if (_alerts.isNotEmpty && _showPopup) ...[
            const ModalBarrier(dismissible: false, color: Colors.black54),
            SafeArea(child: Center(child: _buildPopup())),
          ] else if (_alerts.isNotEmpty)
            SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: _buildBanner(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBanner() => Padding(
    padding: const EdgeInsets.all(8),
    child: Material(
      color: const Color(0xFFB91C1C),
      borderRadius: BorderRadius.circular(10),
      elevation: 5,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _showPopup = true),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.white),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '$_heading · ${_alerts.length} sự kiện',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Text('Xem', style: TextStyle(color: Colors.white)),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _buildPopup() => AlertDialog(
    icon: const Icon(
      Icons.local_fire_department,
      color: Color(0xFFB91C1C),
      size: 42,
    ),
    title: Semantics(
      liveRegion: true,
      child: Text(
        _heading,
        style: const TextStyle(
          color: Color(0xFFB91C1C),
          fontWeight: FontWeight.bold,
        ),
      ),
    ),
    scrollable: true,
    content: SizedBox(
      width: 490,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_connectionLost)
            const Text(
              'Không thể cập nhật trạng thái cảnh báo.',
              style: TextStyle(color: Color(0xFFB91C1C)),
            ),
          if (_actionError != null)
            Text(
              _actionError!,
              style: const TextStyle(color: Color(0xFFB91C1C)),
            ),
          for (final alert in _alerts) _buildAlert(alert),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _resolvingId == null ? _acknowledge : null,
        child: const Text('Đã xem'),
      ),
    ],
  );

  Widget _buildAlert(FireAlert alert) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFFFEF2F2),
      border: Border.all(color: const Color(0xFFFECACA)),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(alert.title, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text('Vị trí: ${alert.location}'),
        Text('Thiết bị: ${alert.sourceReference}'),
        Text('Phát hiện lúc: ${_timeLabel(alert.detectedAt)}'),
        if (alert.isSimulated)
          const Text(
            'Sự kiện mô phỏng',
            style: TextStyle(
              color: Color(0xFFB91C1C),
              fontWeight: FontWeight.w600,
            ),
          ),
        const SizedBox(height: 4),
        Text(alert.message),
        if (widget.resolveAlert != null) ...[
          const SizedBox(height: 8),
          if (_confirmId == alert.id)
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => setState(() => _confirmId = null),
                  child: const Text('Hủy'),
                ),
                FilledButton(
                  onPressed: () => _resolve(alert.id),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFB91C1C),
                  ),
                  child: const Text('Xác nhận tắt'),
                ),
              ],
            )
          else
            OutlinedButton.icon(
              onPressed: _resolvingId == null
                  ? () => setState(() => _confirmId = alert.id)
                  : null,
              icon: const Icon(Icons.notifications_off_outlined),
              label: Text(
                _resolvingId == alert.id ? 'Đang xử lý...' : 'Tắt báo cháy',
              ),
            ),
        ],
      ],
    ),
  );

  String _timeLabel(DateTime instant) {
    final local = instant.toUtc().add(const Duration(hours: 7));
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(local.hour)}:${two(local.minute)} · ${two(local.day)}/${two(local.month)}/${local.year} (giờ VN)';
  }
}
