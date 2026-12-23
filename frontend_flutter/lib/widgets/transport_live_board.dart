import 'package:flutter/material.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../widgets/eduflow_toast.dart';

/// Where every bus is, how old the last fix is, and the trip sheet for its route.
///
/// Read-only on purpose: this is the view a school checks during the morning run.
class TransportLiveBoard extends StatefulWidget {
  const TransportLiveBoard({super.key});

  @override
  State<TransportLiveBoard> createState() => _TransportLiveBoardState();
}

class _TransportLiveBoardState extends State<TransportLiveBoard> {
  bool _isLoading = true;
  List<dynamic> _vehicles = [];
  String? _message;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final res = await ApiService().get('/transport/live');
      if (!mounted) return;
      final map = res is Map<String, dynamic> ? res : <String, dynamic>{};
      setState(() {
        _vehicles = map['vehicles'] is List ? map['vehicles'] as List : [];
        _message = map['message']?.toString();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = friendlyError(e);
      });
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  static String _age(int? seconds) {
    if (seconds == null) return 'no fix yet';
    if (seconds < 90) return '$seconds s ago';
    final minutes = (seconds / 60).round();
    if (minutes < 90) return '$minutes min ago';
    final hours = (minutes / 60).round();
    return '$hours h ago';
  }

  Future<void> _openTripSheet(Map<String, dynamic> vehicle) async {
    final routeId = vehicle['route_id'];
    if (routeId == null) {
      _toast('This bus is not on a route yet, so it has no trip sheet.');
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => _TripSheetDialog(
        routeId: routeId as int,
        routeName: vehicle['route_name']?.toString() ?? 'Route',
        registration: vehicle['registration']?.toString() ?? 'Bus',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!,
                style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white60 : Colors.black54)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _load, child: const Text('Try again')),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('${_vehicles.length} bus(es)',
                style: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.bold)),
            const SizedBox(width: 12),
            if (_message != null)
              Expanded(
                child: Text(_message!,
                    style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white60 : Colors.black54)),
              )
            else
              const Spacer(),
            IconButton(
              tooltip: 'Refresh',
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_vehicles.isEmpty)
          Expanded(
            child: Center(
              child: Text(
                'No bus has been added yet. Add one on the Buses tab and it shows here.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white60 : Colors.black54),
              ),
            ),
          )
        else
          Expanded(
            child: ListView.separated(
              itemCount: _vehicles.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final vehicle = _vehicles[i] as Map<String, dynamic>;
                final position = vehicle['position'] is Map<String, dynamic>
                    ? vehicle['position'] as Map<String, dynamic>
                    : null;
                final stale = position?['stale'] == true;
                final age = position?['age_seconds'] as int?;
                return Card(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    onTap: () => _openTripSheet(vehicle),
                    leading: Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: position == null
                            ? (isDark ? Colors.white12 : Colors.black12)
                            : stale
                                ? Colors.orange.withValues(alpha: 0.15)
                                : Colors.green.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        position == null
                            ? Icons.gps_off_rounded
                            : Icons.directions_bus_filled_rounded,
                        color: position == null
                            ? (isDark ? Colors.white54 : Colors.black45)
                            : stale
                                ? Colors.orange.shade800
                                : Colors.green.shade700,
                      ),
                    ),
                    title: Text(vehicle['registration']?.toString() ?? 'Bus',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(
                      '${vehicle['route_name'] ?? 'No route'} • '
                      '${position == null ? 'No fix yet' : _age(age)}'
                      '${position?['speed_kph'] == null ? '' : ' • ${position!['speed_kph']} km/h'}',
                    ),
                    isThreeLine: false,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (position != null)
                          Text(
                            '${(position['latitude'] as num?)?.toStringAsFixed(4) ?? '-'}, '
                            '${(position['longitude'] as num?)?.toStringAsFixed(4) ?? '-'}',
                            style: TextStyle(
                                fontSize: 11,
                                color: isDark
                                    ? Colors.white54
                                    : Colors.black45),
                          ),
                        const SizedBox(width: 6),
                        const Icon(Icons.chevron_right_rounded, size: 18),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// Who is on the bus for one route today, pickup or drop, and who is not marked.
class _TripSheetDialog extends StatefulWidget {
  final int routeId;
  final String routeName;
  final String registration;

  const _TripSheetDialog({
    required this.routeId,
    required this.routeName,
    required this.registration,
  });

  @override
  State<_TripSheetDialog> createState() => _TripSheetDialogState();
}

class _TripSheetDialogState extends State<_TripSheetDialog> {
  bool _isLoading = true;
  String _direction = 'pickup';
  Map<String, dynamic>? _sheet;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final res = await ApiService().get(
          '/transport/routes/${widget.routeId}/trip',
          queryParams: {'direction': _direction});
      if (!mounted) return;
      setState(() {
        _sheet = res is Map<String, dynamic> ? res : null;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final riders = _sheet?['riders'] is List ? _sheet!['riders'] as List : [];
    final counts = _sheet?['counts'] is Map<String, dynamic>
        ? _sheet!['counts'] as Map<String, dynamic>
        : <String, dynamic>{};
    return AlertDialog(
      title: Text('${widget.routeName} · ${widget.registration}'),
      content: SizedBox(
        width: 460,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'pickup', label: Text('Pickup')),
                    ButtonSegment(value: 'drop', label: Text('Drop')),
                  ],
                  selected: {_direction},
                  onSelectionChanged: (set) {
                    setState(() => _direction = set.first);
                    _load();
                  },
                ),
                const Spacer(),
                if (_sheet?['date'] != null)
                  Text('${_sheet!['date']}',
                      style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white54 : Colors.black45)),
              ],
            ),
            const SizedBox(height: 12),
            if (_isLoading)
              const Expanded(
                  child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              Expanded(
                child: Center(
                  child: Text(_error!,
                      style: TextStyle(
                          fontSize: 13,
                          color:
                              isDark ? Colors.white60 : Colors.black54)),
                ),
              )
            else ...[
              Wrap(
                spacing: 20,
                children: [
                  _count('On board', counts['boarded'] ?? 0, Colors.green),
                  _count('Dropped', counts['dropped'] ?? 0, Colors.blue),
                  _count('Absent', counts['absent'] ?? 0, Colors.red),
                  _count('Not marked', counts['unmarked'] ?? 0, Colors.grey),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: riders.isEmpty
                    ? Center(
                        child: Text(
                          'No student rides this route yet.',
                          style: TextStyle(
                              fontSize: 13,
                              color: isDark
                                  ? Colors.white60
                                  : Colors.black54),
                        ),
                      )
                    : ListView.separated(
                        itemCount: riders.length,
                        separatorBuilder: (_, __) =>
                            const Divider(height: 1),
                        itemBuilder: (context, i) {
                          final rider = riders[i] as Map<String, dynamic>;
                          final status = rider['status']?.toString();
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                                rider['student_name']?.toString() ?? 'Student',
                                style: const TextStyle(fontSize: 13)),
                            subtitle: Text(
                              rider['stop']?.toString() ?? 'No stop',
                              style: const TextStyle(fontSize: 12),
                            ),
                            trailing: _statusChip(status),
                          );
                        },
                      ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Widget _count(String label, dynamic value, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text('$label $value', style: const TextStyle(fontSize: 12)),
      ],
    );
  }

  Widget _statusChip(String? status) {
    final label = switch (status) {
      'boarded' => 'On board',
      'dropped' => 'Dropped',
      'absent' => 'Absent',
      _ => 'Not marked',
    };
    final color = switch (status) {
      'boarded' => Colors.green,
      'dropped' => Colors.blue,
      'absent' => Colors.red,
      _ => Colors.grey,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w600, color: color)),
    );
  }
}
