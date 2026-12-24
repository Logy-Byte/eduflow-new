import '../widgets/eduflow_content_width.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/eduflow_record_title.dart';
import '../widgets/service_directory_controls.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/eduflow_pull_refresh.dart';
import '../widgets/eduflow_ui_components.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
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
  final Object? titleHeroTag;
  final Future<bool> Function(Map<String, dynamic>)? onEditVehicle;
  final Future<bool> Function(Map<String, dynamic>)? onDeleteVehicle;

  const TransportRouteScreen({
    super.key,
    required this.routeId,
    required this.routeName,
    this.titleHeroTag,
    this.onEditVehicle,
    this.onDeleteVehicle,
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
  String _query = '';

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

  Future<void> _deleteRoute() async {
    final route = _route;
    if (route == null) return;
    final riders = _riders.length;
    final ok = await _confirm(
      title: 'Delete this route?',
      body: riders == 0
          ? 'Delete "${route['name']}" and its stops? This cannot be undone.'
          : 'Delete "${route['name']}"? There are $riders student(s), so the server will refuse until they are moved.',
      confirm: 'Delete',
    );
    if (!ok || !mounted) return;
    try {
      await ApiService().delete('/transport/routes/${widget.routeId}');
      if (mounted) Navigator.pop(context);
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<bool> _addStop({Map<String, dynamic>? existing}) async {
    final values = await showStopForm(context,
        initial: existing, nextSequence: _nextSequence);
    if (values == null) return false;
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
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<bool> _removeStop(Map<String, dynamic> stop) async {
    final ok = await _confirm(
      title: 'Remove this stop?',
      body:
          'Remove "${stop['name']}" from this route? Students who use it must be moved to another stop first.',
      confirm: 'Remove',
    );
    if (!ok) return false;
    try {
      await ApiService()
          .delete('/transport/routes/${widget.routeId}/stops/${stop['id']}');
      _toast('Stop removed');
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<bool> _assignRider({Map<String, dynamic>? existing}) async {
    try {
      final res = await ApiService().get('/students');
      if (!mounted) return false;
      final students = res is List ? res : [];
      if (students.isEmpty) {
        _toast('There are no students to put on a bus yet.');
        return false;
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
      if (values == null) return false;
      await ApiService().post('/transport/assignments', values);
      _toast('Student is on the bus');
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<bool> _removeRider(Map<String, dynamic> rider) async {
    if (!mounted ||
        !context.read<AuthProvider>().hasPermission('students.manage'))
      return false;
    final ok = await _confirm(
      title: 'Remove rider?',
      body: 'Take ${rider['student_name'] ?? 'this student'} off this route?',
      confirm: 'Remove rider',
    );
    if (!mounted ||
        !ok ||
        !context.read<AuthProvider>().hasPermission('students.manage'))
      return false;
    try {
      final assignments =
          await ApiService().get('/transport/assignments', queryParams: {
        'route_id': widget.routeId,
        'student_id': rider['student_id'],
      });
      if (!mounted) return false;
      final rows = assignments is List ? assignments : [];
      if (rows.isEmpty) {
        _toast('That assignment is already gone.');
        await _load();
        return false;
      }
      final id = (rows.first as Map<String, dynamic>)['id'];
      if (!mounted ||
          !context.read<AuthProvider>().hasPermission('students.manage'))
        return false;
      await ApiService().delete('/transport/assignments/$id');
      _toast('Student taken off the bus');
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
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
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const EduFlowIcon(Icons.delete_outline, size: 18),
              const SizedBox(width: 8),
              Flexible(child: Text(confirm))
            ]),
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
    final stops = filterServiceDirectory(
        _stops, _query, ['name', 'pickup_time', 'drop_time']);
    final riders = filterServiceDirectory(_riders, _query,
        ['full_name', 'student_name', 'direction', 'stop_name']);
    final vehicles = filterServiceDirectory(
        _vehicles, _query, ['registration', 'driver_name']);
    return Scaffold(
      appBar: AppBar(
        leading: EduFlowBackButton.maybe(context),
        title: EduFlowRecordTitle(
            title: route['name']?.toString() ?? widget.routeName,
            tag: widget.titleHeroTag,
            style: Theme.of(context)
                .textTheme
                .titleLarge!
                .copyWith(fontWeight: FontWeight.w700)),
        actions: [
          if (canManage)
            IconButton(
              onPressed: _isLoading || _route == null ? null : _editRoute,
              icon: const EduFlowIcon(Icons.edit_outlined),
              tooltip: 'Edit route',
              style: eduFlowDetailActionStyle(context),
            ),
          if (canManage)
            IconButton(
              icon: const EduFlowIcon(Icons.delete_outline_rounded),
              tooltip: 'Delete route',
              style: eduFlowDetailActionStyle(context),
              onPressed: _isLoading || _route == null ? null : _deleteRoute,
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: EduFlowContentWidth(child: EduFlowPullRefresh(
        onRefresh: _load,
        enabled: !_isLoading,
        child: _isLoading
            ? const Center(child: EduFlowLoadingIndicator())
            : ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  ServiceDirectorySearch(
                      hint: 'Search route records…',
                      onChanged: (v) => setState(() => _query = v)),
                  const SizedBox(height: 12),
                  _headerCard(route),
                  const SizedBox(height: 20),
                  _sectionTitle('Stops in order',
                      trailing: canManage
                          ? TextButton.icon(
                              onPressed: () => _addStop(),
                              icon: const EduFlowIcon(
                                  Icons.add_location_alt_outlined),
                              label: const Text('Add stop'),
                            )
                          : null),
                  if (_stops.isEmpty)
                    _emptyNote(
                        'No stops yet. Add them in the order the bus reaches them, with the pickup and drop time at each.')
                  else if (stops.isEmpty)
                    _emptyNote('No stops match that search.')
                  else
                    EduFlowPagedSection(
                        key: const ValueKey('route-stops-pages'),
                        resetKey: _query,
                        totalItems: stops.length,
                        itemBuilder: (_, index) => _stopTile(stops[index])),
                  const SizedBox(height: 24),
                  _sectionTitle('Students on this bus',
                      trailing: canManage
                          ? TextButton.icon(
                              onPressed: () => _assignRider(),
                              icon: const EduFlowIcon(
                                  Icons.person_add_alt_1_outlined),
                              label: const Text('Add student'),
                            )
                          : null),
                  if (_riders.isEmpty)
                    _emptyNote(
                        'No students ride this route yet. Add one and pick their stop.')
                  else if (riders.isEmpty)
                    _emptyNote('No students match that search.')
                  else
                    EduFlowPagedSection(
                        key: const ValueKey('route-riders-pages'),
                        resetKey: _query,
                        totalItems: riders.length,
                        itemBuilder: (_, index) => _riderTile(riders[index])),
                  const SizedBox(height: 24),
                  _sectionTitle('Buses on this route'),
                  if (_vehicles.isEmpty)
                    _emptyNote(
                        'No bus is assigned to this run. Add one from the Buses tab and set its route.')
                  else if (vehicles.isEmpty)
                    _emptyNote('No buses match that search.')
                  else
                    EduFlowPagedSection(
                        key: const ValueKey('route-buses-pages'),
                        resetKey: _query,
                        totalItems: vehicles.length,
                        itemBuilder: (_, index) =>
                            _vehicleTile(vehicles[index], canManage)),
                  const SizedBox(height: 40),
                ],
              ),
      )),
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
                  EduFlowIcon(Icons.trip_origin_rounded,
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
      child: ServiceRecordTile(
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
        title: EduFlowRecordTitle(
            title: stop['name']?.toString() ?? 'Stop',
            tag: stop['id'] == null ? null : 'route-stop-${stop['id']}',
            style: const TextStyle(fontWeight: FontWeight.w600),
            maxLines: 2),
        dense: true,
        subtitle: Text(pickup == null
            ? 'Stop ${stop['sequence'] ?? '-'}'
            : 'Pickup $pickup'),
        onTap: () async {
          final action = await showReadOnlyRecord(context,
              heading: 'Bus stop',
              titleHeroTag:
                  stop['id'] == null ? null : 'route-stop-${stop['id']}',
              title: stop['name']?.toString() ?? 'Stop',
              icon: Icons.add_location_alt_outlined,
              fields: {
                'Sequence': stop['sequence'],
                'Pickup': pickup,
                'Drop': drop,
                'Monthly fee': fee
              },
              canEdit: canManage,
              canDelete: canManage,
              onEdit: canManage ? () => _addStop(existing: stop) : null,
              onDelete: canManage ? () => _removeStop(stop) : null);
          if (!mounted) return;
          if (action == RecordPageAction.edit) await _addStop(existing: stop);
          if (action == RecordPageAction.delete) await _removeStop(stop);
        },
        trailing: canManage
            ? PopupMenuButton<String>(
                icon: const EduFlowIcon(Icons.more_vert_rounded),
                tooltip: 'Stop actions',
                padding: EdgeInsets.zero,
                onSelected: (v) =>
                    v == 'edit' ? _addStop(existing: stop) : _removeStop(stop),
                itemBuilder: (_) => const [
                  PopupMenuItem(
                      value: 'edit',
                      child: EduFlowActionLabel(
                          icon: Icons.edit_outlined, label: 'Edit')),
                  PopupMenuItem(
                      value: 'remove',
                      child: EduFlowActionLabel(
                          icon: Icons.delete_outline, label: 'Remove')),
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
      child: ServiceRecordTile(
        leading: const EduFlowIcon(Icons.airline_seat_recline_normal_rounded),
        title: EduFlowRecordTitle(
            title: rider['full_name']?.toString() ?? 'Student',
            tag: rider['id'] == null ? null : 'route-rider-${rider['id']}',
            style: const TextStyle(fontWeight: FontWeight.w600),
            maxLines: 2),
        dense: true,
        subtitle: Text(stopName ?? 'No stop'),
        onTap: () async {
          final action = await showReadOnlyRecord(context,
              heading: 'Transport rider',
              titleHeroTag:
                  rider['id'] == null ? null : 'route-rider-${rider['id']}',
              title: rider['full_name']?.toString() ?? 'Student',
              icon: Icons.airline_seat_recline_normal_rounded,
              fields: {'Stop': stopName, 'Direction': directionLabel},
              canEdit: canManage,
              canDelete: canManage,
              onEdit: canManage
                  ? () => _assignRider(existing: {
                        ...rider,
                        'route_id': widget.routeId,
                      })
                  : null,
              onDelete: canManage ? () => _removeRider(rider) : null);
          if (mounted && action == RecordPageAction.delete)
            await _removeRider(rider);
        },
        trailing: canManage
            ? PopupMenuButton<String>(
                tooltip: 'Rider actions',
                icon: const EduFlowIcon(Icons.more_vert_rounded),
                onSelected: (_) => _removeRider(rider),
                itemBuilder: (_) => const [
                  PopupMenuItem(
                      value: 'remove',
                      child: EduFlowActionLabel(
                          icon: Icons.person_remove_outlined,
                          label: 'Take off this bus'))
                ],
              )
            : null,
      ),
    );
  }

  Widget _vehicleTile(dynamic entry, bool canManage) {
    final vehicle = <String, dynamic>{...entry as Map<String, dynamic>};
    vehicle['route_id'] ??= widget.routeId;
    final canEdit = canManage && widget.onEditVehicle != null;
    final canDelete = canManage && widget.onDeleteVehicle != null;
    Future<bool> run(RecordPageAction action) async {
      final changed = action == RecordPageAction.edit && canEdit
          ? await widget.onEditVehicle!(vehicle)
          : action == RecordPageAction.delete && canDelete
              ? await widget.onDeleteVehicle!(vehicle)
              : false;
      if (mounted && changed) await _load();
      return changed;
    }

    final driver = vehicle['driver_name']?.toString();
    final phone = vehicle['driver_phone']?.toString();
    return EduFlowModuleCard(
      margin: const EdgeInsets.only(bottom: 10),
      child: ServiceRecordTile(
        leading: const EduFlowIcon(Icons.directions_bus_rounded),
        title: EduFlowRecordTitle(
            title: vehicle['registration']?.toString() ?? 'Bus',
            tag: vehicle['id'] == null ? null : 'route-bus-${vehicle['id']}',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        dense: true,
        subtitle: Text('${vehicle['capacity'] ?? 0} seats'),
        onTap: () async {
          final action = await showReadOnlyRecord(context,
              heading: 'Bus details',
              titleHeroTag:
                  vehicle['id'] == null ? null : 'route-bus-${vehicle['id']}',
              metricLabel: 'Seat capacity',
              title: vehicle['registration']?.toString() ?? 'Bus',
              icon: Icons.directions_bus_rounded,
              fields: {
                'Seat capacity': vehicle['capacity'],
                'Route': _route?['name'] ?? widget.routeName,
                'Driver': driver,
                'Phone': phone,
                'Attendant': vehicle['attendant_name'],
                if (vehicle['available_seats'] != null)
                  'Available seats': vehicle['available_seats'],
              },
              canEdit: canEdit,
              canDelete: canDelete,
              onEdit: canEdit ? () => run(RecordPageAction.edit) : null,
              onDelete: canDelete ? () => run(RecordPageAction.delete) : null);
          if (action != null && mounted) await run(action);
        },
        trailing: canEdit || canDelete
            ? PopupMenuButton<RecordPageAction>(
                tooltip: 'Bus actions',
                icon: const EduFlowIcon(Icons.more_vert_rounded),
                onSelected: run,
                itemBuilder: (_) => [
                  if (canEdit)
                    const PopupMenuItem(
                        value: RecordPageAction.edit,
                        child: EduFlowActionLabel(
                            icon: Icons.edit_outlined, label: 'Edit')),
                  if (canDelete)
                    const PopupMenuItem(
                        value: RecordPageAction.delete,
                        child: EduFlowActionLabel(
                            icon: Icons.delete_outline_rounded,
                            label: 'Delete')),
                ],
              )
            : null,
      ),
    );
  }
}
