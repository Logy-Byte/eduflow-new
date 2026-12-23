import '../widgets/eduflow_module_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/transport_forms.dart';

/// One bus run: its stops in order, the buses on it, and the students who ride it.
class TransportRouteScreen extends StatefulWidget {
  final int routeId;
  final String routeName;

  const TransportRouteScreen({
    super.key,
    required this.routeId,
    required this.routeName,
  });

  @override
  State<TransportRouteScreen> createState() => _TransportRouteScreenState();
}

class _TransportRouteScreenState extends State<TransportRouteScreen> {
  bool _isLoading = true;
  Map<String, dynamic>? _route;
  List<dynamic> _stops = [];
  List<dynamic> _vehicles = [];
  List<dynamic> _riders = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().get('/transport/routes/${widget.routeId}');
      if (!mounted) return;
      final route = res is Map<String, dynamic> ? res : <String, dynamic>{};
      setState(() {
        _route = route;
        _stops = route['stops'] is List ? route['stops'] as List : [];
        _vehicles = route['vehicles'] is List ? route['vehicles'] as List : [];
        _riders = route['riders'] is List ? route['riders'] as List : [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _toast(friendlyError(e));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  int get _nextSequence {
    var max = 0;
    for (final s in _stops) {
      final seq = (s as Map<String, dynamic>)['sequence'];
      if (seq is int && seq > max) max = seq;
    }
    return max + 1;
  }

  Future<void> _editRoute() async {
    final route = _route;
    if (route == null) return;
    final values = await showRouteForm(context, initial: route);
    if (values == null) return;
    try {
      await ApiService().patch('/transport/routes/${widget.routeId}', values);
      _toast('Route saved');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _addStop({Map<String, dynamic>? existing}) async {
    final values = await showStopForm(context,
        initial: existing, nextSequence: _nextSequence);
    if (values == null) return;
    try {
      if (existing == null) {
        await ApiService()
            .post('/transport/routes/${widget.routeId}/stops', values);
        _toast('Stop added');
      } else {
        await ApiService().patch(
            '/transport/routes/${widget.routeId}/stops/${existing['id']}',
            values);
        _toast('Stop saved');
      }
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _removeStop(Map<String, dynamic> stop) async {
    final ok = await _confirm(
      title: 'Remove this stop?',
      body:
          'Remove "${stop['name']}" from this route? Students who use it must be moved to another stop first.',
      confirm: 'Remove',
    );
    if (!ok) return;
    try {
      await ApiService()
          .delete('/transport/routes/${widget.routeId}/stops/${stop['id']}');
      _toast('Stop removed');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _assignRider({Map<String, dynamic>? existing}) async {
    try {
      final res = await ApiService().get('/students');
      if (!mounted) return;
      final students = res is List ? res : [];
      if (students.isEmpty) {
        _toast('There are no students to put on a bus yet.');
        return;
      }
      final route = _route ?? {'id': widget.routeId, 'name': widget.routeName};
      final values = await showRiderForm(
        context,
        students: students,
        routes: [route],
        fixedRouteId: widget.routeId,
        fixedRouteStops: _stops,
        loadStops: (_) async => _stops,
        initial: existing,
      );
      if (values == null) return;
      await ApiService().post('/transport/assignments', values);
      _toast('Student is on the bus');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _removeRider(Map<String, dynamic> rider) async {
    try {
      final assignments =
          await ApiService().get('/transport/assignments', queryParams: {
        'route_id': widget.routeId,
        'student_id': rider['student_id'],
      });
      if (!mounted) return;
      final rows = assignments is List ? assignments : [];
      if (rows.isEmpty) {
        _toast('That assignment is already gone.');
        await _load();
        return;
      }
      final id = (rows.first as Map<String, dynamic>)['id'];
      await ApiService().delete('/transport/assignments/$id');
      _toast('Student taken off the bus');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String confirm,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(confirm),
          ),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('students.manage');
    final route = _route ?? <String, dynamic>{};
    return Scaffold(
      appBar: AppBar(
        title: Text(route['name']?.toString() ?? widget.routeName,
            style: const TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          if (canManage)
            TextButton.icon(
              onPressed: _editRoute,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit route'),
            ),
          IconButton(
            tooltip: 'Reload',
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  _headerCard(route),
                  const SizedBox(height: 20),
                  _sectionTitle('Stops in order',
                      trailing: canManage
                          ? TextButton.icon(
                              onPressed: () => _addStop(),
                              icon: const Icon(Icons.add_location_alt_outlined),
                              label: const Text('Add stop'),
                            )
                          : null),
                  if (_stops.isEmpty)
                    _emptyNote(
                        'No stops yet. Add them in the order the bus reaches them, with the pickup and drop time at each.')
                  else
                    ..._stops.map(_stopTile),
                  const SizedBox(height: 24),
                  _sectionTitle('Students on this bus',
                      trailing: canManage
                          ? TextButton.icon(
                              onPressed: () => _assignRider(),
                              icon: const Icon(Icons.person_add_alt_1_outlined),
                              label: const Text('Add student'),
                            )
                          : null),
                  if (_riders.isEmpty)
                    _emptyNote(
                        'No students ride this route yet. Add one and pick their stop.')
                  else
                    ..._riders.map(_riderTile),
                  const SizedBox(height: 24),
                  _sectionTitle('Buses on this route'),
                  if (_vehicles.isEmpty)
                    _emptyNote(
                        'No bus is assigned to this run. Add one from the Buses tab and set its route.')
                  else
                    ..._vehicles.map(_vehicleTile),
                  const SizedBox(height: 40),
                ],
              ),
            ),
    );
  }

  Widget _headerCard(Map<String, dynamic> route) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fee = route['monthly_fee'] ?? 0;
    final start = route['start_point']?.toString();
    final end = route['end_point']?.toString();
    return EduFlowModuleCard(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (start != null || end != null) ...[
              Row(
                children: [
                  Icon(Icons.trip_origin_rounded,
                      size: 16, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${start ?? 'Start'} → ${end ?? 'Campus'}',
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
            ],
            Wrap(
              spacing: 24,
              runSpacing: 12,
              children: [
                _stat('Stops', '${_stops.length}'),
                _stat('Riders', '${_riders.length}'),
                _stat('Buses', '${_vehicles.length}'),
                _stat('Monthly fee', '₹$fee'),
                if (route['code'] != null) _stat('Code', '${route['code']}'),
              ],
            ),
            if (route['is_active'] == false) ...[
              const SizedBox(height: 12),
              Text(
                  'This route is retired and does not show on the transport list.',
                  style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? Colors.orange.shade200
                          : Colors.orange.shade900)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _stat(String label, String value) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(
                fontSize: 11,
                letterSpacing: 0.4,
                color: isDark ? Colors.white54 : Colors.black45)),
        const SizedBox(height: 2),
        Text(value,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _sectionTitle(String text, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(text,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _emptyNote(String text) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(text,
          style: TextStyle(
              fontSize: 13, color: isDark ? Colors.white60 : Colors.black54)),
    );
  }

  Widget _stopTile(dynamic entry) {
    final stop = entry as Map<String, dynamic>;
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('students.manage');
    final pickup = stop['pickup_time']?.toString();
    final drop = stop['drop_time']?.toString();
    final fee = stop['monthly_fee'];
    return EduFlowModuleCard(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          radius: 16,
          backgroundColor:
              Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
          child: Text('${stop['sequence'] ?? '-'}',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.primary)),
        ),
        title: Text(stop['name']?.toString() ?? 'Stop',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text([
          if (pickup != null && pickup.isNotEmpty) 'Pickup $pickup',
          if (drop != null && drop.isNotEmpty) 'Drop $drop',
          if (fee != null && fee != 0) '₹$fee',
        ].join(' • ')),
        trailing: canManage
            ? PopupMenuButton<String>(
                tooltip: 'Stop actions',
                padding: EdgeInsets.zero,
                onSelected: (v) =>
                    v == 'edit' ? _addStop(existing: stop) : _removeStop(stop),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'remove', child: Text('Remove')),
                ],
              )
            : null,
      ),
    );
  }

  Widget _riderTile(dynamic entry) {
    final rider = entry as Map<String, dynamic>;
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('students.manage');
    String? stopName;
    for (final s in _stops) {
      final stop = s as Map<String, dynamic>;
      if (stop['id'] == rider['stop_id']) {
        stopName = stop['name']?.toString();
        break;
      }
    }
    final direction = rider['direction']?.toString();
    final directionLabel = direction == 'pickup'
        ? 'Pickup only'
        : direction == 'drop'
            ? 'Drop only'
            : 'Both ways';
    return EduFlowModuleCard(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: const Icon(Icons.airline_seat_recline_normal_rounded),
        title: Text(rider['full_name']?.toString() ?? 'Student',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text('${stopName ?? 'No stop'} • $directionLabel'),
        trailing: canManage
            ? IconButton(
                tooltip: 'Take off this bus',
                icon: const Icon(Icons.person_remove_outlined),
                onPressed: () => _removeRider(rider),
              )
            : null,
      ),
    );
  }

  Widget _vehicleTile(dynamic entry) {
    final vehicle = entry as Map<String, dynamic>;
    final driver = vehicle['driver_name']?.toString();
    final phone = vehicle['driver_phone']?.toString();
    return EduFlowModuleCard(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: const Icon(Icons.directions_bus_rounded),
        title: Text(vehicle['registration']?.toString() ?? 'Bus',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text([
          '${vehicle['capacity'] ?? 0} seats',
          if (driver != null && driver.isNotEmpty) 'Driver $driver',
          if (phone != null && phone.isNotEmpty) phone,
        ].join(' • ')),
      ),
    );
  }
}
