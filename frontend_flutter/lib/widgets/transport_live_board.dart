import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import 'eduflow_pull_refresh.dart';
import 'service_directory_controls.dart';
import 'eduflow_ui_components.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'eduflow_module_scaffold.dart';
import 'package:flutter/material.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../widgets/eduflow_toast.dart';

/// Where every bus is, how old the last fix is, and the trip sheet for its route.
Map<String, int> transportTripCounts(List<dynamic> riders) {
  final result = {'boarded': 0, 'dropped': 0, 'absent': 0, 'unmarked': 0};
  for (final rider in riders.whereType<Map>()) {
    final status = rider['status']?.toString();
    final key = const ['boarded', 'dropped', 'absent'].contains(status)
        ? status!
        : 'unmarked';
    result[key] = result[key]! + 1;
  }
  return result;
}

/// Read-only on purpose: this is the view a school checks during the morning run.
class TransportLiveBoard extends StatefulWidget {
  const TransportLiveBoard({super.key, this.searchQuery});
  final String? searchQuery;

  @override
  State<TransportLiveBoard> createState() => _TransportLiveBoardState();
}

class _TransportLiveBoardState extends State<TransportLiveBoard> {
  bool _isLoading = true;
  List<dynamic> _vehicles = [];
  String _query = '';
  String get _effectiveQuery => widget.searchQuery ?? _query;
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
    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => _TripSheetDialog(
        routeId: routeId as int,
        routeName: vehicle['route_name']?.toString() ?? 'Route',
        registration: vehicle['registration']?.toString() ?? 'Bus',
      ),
    );
  }

  @override
  Widget build(BuildContext context) => EduFlowPullRefresh(
      onRefresh: _load, enabled: !_isLoading, child: _buildBody(context));

  Widget _buildBody(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (_isLoading) {
      return const Center(child: EduFlowLoadingIndicator());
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
    final rows = filterServiceDirectory(
        _vehicles, _effectiveQuery, ['registration', 'route_name']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.searchQuery == null) ...[
          ServiceDirectorySearch(
              hint: 'Search live buses…',
              onChanged: (v) => setState(() => _query = v)),
          const SizedBox(height: 10),
        ],
        Row(
          children: [
            Text('${_vehicles.length} bus(es)',
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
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
          ],
        ),
        const SizedBox(height: 8),
        if (rows.isEmpty)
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
            child: EduFlowPagedModuleList(
              resetKey: _effectiveQuery,
              totalItems: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final vehicle = rows[i] as Map<String, dynamic>;
                final position = vehicle['position'] is Map<String, dynamic>
                    ? vehicle['position'] as Map<String, dynamic>
                    : null;
                final stale = position?['stale'] == true;
                final age = position?['age_seconds'] as int?;
                return EduFlowModuleCard(
                  margin: EdgeInsets.zero,
                  child: ServiceRecordTile(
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
                      child: EduFlowIcon(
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
                      '${position?['speed_kph'] == null ? '' : ' • ${position!['speed_kph']} km/h'}'
                      '${position == null ? '' : '\n${(position['latitude'] as num?)?.toStringAsFixed(4) ?? '-'}, ${(position['longitude'] as num?)?.toStringAsFixed(4) ?? '-'}'}',
                    ),
                    trailing: const EduFlowIcon(Icons.chevron_right_rounded,
                        size: 18),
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
      final direction = _direction;
      final res = await ApiService().get(
          '/transport/routes/${widget.routeId}/trip',
          queryParams: {'direction': direction});
      if (!mounted || direction != _direction) return;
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
    final counts = transportTripCounts(riders);
    return EduFlowFormSheet(
      title: '${widget.routeName} · ${widget.registration}',
      icon: Icons.directions_bus_outlined,
      body: SizedBox(
        width: double.infinity,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                EduFlowFilterTabs<String>(
                  items: const ['pickup', 'drop'],
                  selectedItem: _direction,
                  labelBuilder: (v) => v == 'pickup' ? 'Pickup' : 'Drop',
                  onSelected: (v) {
                    setState(() => _direction = v);
                    _load();
                  },
                ),
                if (_sheet?['date'] != null)
                  Text('${_sheet!['date']}',
                      style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white54 : Colors.black45)),
              ],
            ),
            const SizedBox(height: 12),
            if (_isLoading)
              const Expanded(child: Center(child: EduFlowLoadingIndicator()))
            else if (_error != null)
              Expanded(
                child: Center(
                  child: Text(_error!,
                      style: TextStyle(
                          fontSize: 13,
                          color: isDark ? Colors.white60 : Colors.black54)),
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
                              color: isDark ? Colors.white60 : Colors.black54),
                        ),
                      )
                    : EduFlowPagedModuleList(
                        resetKey: _direction,
                        totalItems: riders.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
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
                              (rider['stop'] ?? rider['stop_name'])
                                      ?.toString() ??
                                  'Stop not recorded',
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
