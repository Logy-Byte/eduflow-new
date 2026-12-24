import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/eduflow_record_title.dart';
import '../widgets/service_directory_controls.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/module_directory_row.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_scroll_fab.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/transport_fee_run.dart';
import '../widgets/transport_forms.dart';
import '../widgets/transport_live_board.dart';
import 'transport_route_screen.dart';

/// Transport: the bus runs, the buses that drive them, and who rides where.
class TransportScreen extends StatefulWidget {
  const TransportScreen({super.key});

  @override
  State<TransportScreen> createState() => _TransportScreenState();
}

class _TransportScreenState extends State<TransportScreen> {
  static const _allTabs = ['Routes', 'Buses', 'Riders', 'Fees', 'Live'];

  String _tab = 'Routes';
  String _search = '';
  bool _isLoading = true;
  List<dynamic> _routes = [];
  List<dynamic> _vehicles = [];
  List<dynamic> _riders = [];

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        ApiService().get('/transport/routes'),
        ApiService().get('/transport/vehicles'),
        ApiService().get('/transport/assignments'),
      ]);
      if (!mounted) return;
      setState(() {
        _routes = results[0] is List ? results[0] as List : [];
        _vehicles = results[1] is List ? results[1] as List : [];
        _riders = results[2] is List ? results[2] as List : [];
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

  String _routeName(int? id) {
    for (final r in _routes) {
      final route = r as Map<String, dynamic>;
      if (route['id'] == id) return route['name']?.toString() ?? 'Route';
    }
    return 'No route';
  }

  Future<List<dynamic>> _loadStops(int routeId) async {
    final res = await ApiService().get('/transport/routes/$routeId');
    if (res is Map<String, dynamic>) {
      final stops = res['stops'];
      if (stops is List) return stops;
    }
    return [];
  }

  Future<List<dynamic>> _students() async {
    final res = await ApiService().get('/students');
    return res is List ? res : [];
  }

  // ---------------------------------------------------------------- routes

  Future<void> _saveRoute({Map<String, dynamic>? existing}) async {
    final values = await showRouteForm(context, initial: existing);
    if (values == null) return;
    try {
      if (existing == null) {
        await ApiService().post('/transport/routes', values);
        _toast('Route added');
      } else {
        await ApiService().patch('/transport/routes/${existing['id']}', values);
        _toast('Route saved');
      }
      await _loadAll();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _deleteRoute(Map<String, dynamic> route) async {
    final riders = route['rider_count'] ?? 0;
    final ok = await _confirm(
      title: 'Delete this route?',
      body: riders == 0
          ? 'Delete "${route['name']}" and its stops? This cannot be undone.'
          : 'Delete "${route['name']}"? It has $riders student(s) on it, so the server will refuse until they are moved to another route.',
      confirm: 'Delete',
    );
    if (!ok) return;
    try {
      await ApiService().delete('/transport/routes/${route['id']}');
      _toast('Route deleted');
      await _loadAll();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _openRoute(Map<String, dynamic> route,
      [Object? identity]) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => TransportRouteScreen(
        routeId: route['id'] as int,
        routeName: route['name']?.toString() ?? 'Route',
        titleHeroTag: identity,
        onEditVehicle: (vehicle) => _saveVehicle(existing: vehicle),
        onDeleteVehicle: _deleteVehicle,
      ),
    ));
    if (!mounted) return;
    await _loadAll();
  }

  // -------------------------------------------------------------- vehicles

  Future<bool> _saveVehicle({Map<String, dynamic>? existing}) async {
    final values =
        await showVehicleForm(context, routes: _routes, initial: existing);
    if (values == null) return false;
    try {
      if (existing == null) {
        await ApiService().post('/transport/vehicles', values);
        _toast('Bus added');
      } else {
        await ApiService()
            .patch('/transport/vehicles/${existing['id']}', values);
        _toast('Bus saved');
      }
      await _loadAll();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<bool> _deleteVehicle(Map<String, dynamic> vehicle) async {
    final ok = await _confirm(
      title: 'Remove this bus?',
      body:
          'Remove ${vehicle['registration']}? Its tracker and position history are removed with it. Students stay on the route and can be given another bus.',
      confirm: 'Remove',
    );
    if (!ok) return false;
    try {
      await ApiService().delete('/transport/vehicles/${vehicle['id']}');
      _toast('Bus removed');
      await _loadAll();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  // --------------------------------------------------------------- riders

  Future<bool> _assignRider({Map<String, dynamic>? existing}) async {
    if (_routes.isEmpty) {
      _toast('Add a route first, then put students on it.');
      return false;
    }
    try {
      final students = await _students();
      if (!mounted) return false;
      if (students.isEmpty) {
        _toast('There are no students to put on a bus yet.');
        return false;
      }
      final values = await showRiderForm(
        context,
        students: students,
        routes: _routes,
        loadStops: _loadStops,
        initial: existing,
      );
      if (values == null) return false;
      await ApiService().post('/transport/assignments', values);
      _toast('Student is on the bus');
      await _loadAll();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<bool> _removeRider(Map<String, dynamic> rider) async {
    final ok = await _confirm(
      title: 'Take this student off the bus?',
      body:
          '${rider['student_name'] ?? 'This student'} will no longer ride ${rider['route_name'] ?? 'this route'}.',
      confirm: 'Take off',
    );
    if (!ok) return false;
    try {
      await ApiService().delete('/transport/assignments/${rider['id']}');
      _toast('Student taken off the bus');
      await _loadAll();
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

  // ------------------------------------------------------------------ view

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('students.manage');
    final canSeeFees = auth.hasPermission('fees.manage') ||
        auth.hasPermission('fees.collect') ||
        auth.hasPermission('reports.view');
    final tabs = _allTabs.where((t) => t != 'Fees' || canSeeFees).toList();
    final activeTab = tabs.contains(_tab) ? _tab : tabs.first;
    return EduFlowModuleScaffold(
      title: 'Transport',
      scrollBehindNavigation: true,
      subtitle: 'Routes, fleet, riders and transport services',
      icon: Icons.directions_bus_rounded,
      refreshEnabled: !_isLoading,
      onReload: ['Fees', 'Live'].contains(activeTab) ? null : _loadAll,
      floatingActionButton: canManage &&
              (activeTab == 'Routes' ||
                  activeTab == 'Buses' ||
                  activeTab == 'Riders')
          ? EduFlowAdaptiveFab(
              onPressed: () {
                if (activeTab == 'Routes') {
                  _saveRoute();
                } else if (activeTab == 'Buses') {
                  _saveVehicle();
                } else {
                  _assignRider();
                }
              },
              icon: const EduFlowIcon(Icons.add),
              label: Text(activeTab == 'Routes'
                  ? 'Add route'
                  : activeTab == 'Buses'
                      ? 'Add bus'
                      : 'Add student'),
            )
          : null,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ServiceDirectorySearch(
                key: ValueKey(activeTab),
                hint: activeTab == 'Fees'
                    ? 'Search transport fees…'
                    : activeTab == 'Live'
                        ? 'Search live buses…'
                        : 'Search ${activeTab.toLowerCase()}…',
                onChanged: (v) => setState(() => _search = v)),
            const SizedBox(height: 12),
            EduFlowFilterTabs<String>(
              items: tabs,
              selectedItem: activeTab,
              labelBuilder: (t) => t,
              onSelected: (t) => setState(() {
                _tab = t;
                _search = "";
              }),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: activeTab == 'Fees'
                  ? TransportFeeRun(
                      canRun: auth.hasPermission('fees.manage'),
                      searchQuery: _search)
                  : activeTab == 'Live'
                      ? TransportLiveBoard(searchQuery: _search)
                      : _isLoading
                          ? const Center(child: EduFlowLoadingIndicator())
                          : activeTab == 'Routes'
                              ? _routesList(canManage)
                              : activeTab == 'Buses'
                                  ? _vehiclesList(canManage)
                                  : _ridersList(canManage),
            ),
          ],
        ),
      ),
    );
  }

  Widget _routesList(bool canManage) {
    final rows = filterServiceDirectory(
        _routes, _search, ['name', 'start_point', 'end_point', 'code']);
    if (rows.isEmpty && _search.trim().isNotEmpty)
      return const ServiceDirectoryEmpty(
          icon: Icons.search, title: 'No matching routes');
    if (rows.isEmpty) {
      return _empty(
        icon: Icons.route_rounded,
        title: 'No bus routes yet',
        body: canManage
            ? 'Add the first run: give it a name, the points it starts and ends at, and the monthly fee a rider pays. Stops and students come next.'
            : 'Once a route is added it shows here with its stops and riders.',
      );
    }
    return EduFlowPagedModuleList(
      key: const ValueKey('transport-routes-pages'),
      resetKey: _search,
      totalItems: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final route = rows[i] as Map<String, dynamic>;
        return ModuleDirectoryRow(
          title: route['name']?.toString() ?? 'Route',
          icon: Icons.directions_bus_filled_rounded,
          caption:
              '${route['stop_count'] ?? 0} stops · ${route['rider_count'] ?? 0} riders',
          menuTooltip: 'Route actions',
          onOpenWithIdentity: (identity) => _openRoute(route, identity),
          actions: [
            if (canManage) ...[
              ModuleDirectoryAction(Icons.edit_outlined, 'Edit',
                  () => _saveRoute(existing: route)),
              ModuleDirectoryAction(
                  Icons.delete_outline, 'Delete', () => _deleteRoute(route),
                  destructive: true),
            ],
          ],
        );
      },
    );
  }

  Widget _vehiclesList(bool canManage) {
    final rows = filterServiceDirectory(_vehicles, _search,
        ['registration_number', 'registration', 'driver_name', 'route_name']);
    if (rows.isEmpty && _search.trim().isNotEmpty)
      return const ServiceDirectoryEmpty(
          icon: Icons.search, title: "No matching records");
    if (rows.isEmpty) {
      return _empty(
        icon: Icons.directions_bus_rounded,
        title: 'No buses yet',
        body: canManage
            ? 'Add the bus itself: registration, seats, the driver and their phone, then put it on a route.'
            : 'Once a bus is added it shows here with the route it runs.',
      );
    }
    return EduFlowPagedModuleList(
      key: const ValueKey('transport-buses-pages'),
      resetKey: _search,
      totalItems: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final vehicle = rows[i] as Map<String, dynamic>;
        final driver = vehicle['driver_name']?.toString();
        final phone = vehicle['driver_phone']?.toString();
        return EduFlowModuleCard(
          child: ServiceRecordTile(
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .primary
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: EduFlowIcon(Icons.directions_bus_rounded,
                  color: Theme.of(context).colorScheme.primary),
            ),
            title: EduFlowRecordTitle(
                title: vehicle['registration']?.toString() ?? 'Bus',
                tag: vehicle['id'] == null
                    ? null
                    : 'bus-directory-${vehicle['id']}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            dense: true,
            subtitle: Text(_routeName(vehicle['route_id'] as int?)),
            onTap: () async {
              final action = await showReadOnlyRecord(context,
                  heading: 'Bus details',
                  titleHeroTag: vehicle['id'] == null
                      ? null
                      : 'bus-directory-${vehicle['id']}',
                  metricLabel: 'Seat capacity',
                  title: vehicle['registration']?.toString() ?? 'Bus',
                  icon: Icons.directions_bus_rounded,
                  fields: {
                    'Seat capacity': vehicle['capacity'],
                    'Route': _routeName(vehicle['route_id'] as int?),
                    'Driver': driver,
                    'Phone': phone,
                    'Attendant': vehicle['attendant_name'],
                    if (vehicle['available_seats'] != null)
                      'Available seats': vehicle['available_seats'],
                  },
                  canEdit: canManage,
                  canDelete: canManage,
                  onEdit:
                      canManage ? () => _saveVehicle(existing: vehicle) : null,
                  onDelete: canManage ? () => _deleteVehicle(vehicle) : null);
              if (!mounted) return;
              if (action == RecordPageAction.edit)
                await _saveVehicle(existing: vehicle);
              if (action == RecordPageAction.delete)
                await _deleteVehicle(vehicle);
            },
            trailing: canManage
                ? PopupMenuButton<String>(
                    icon: const EduFlowIcon(Icons.more_vert_rounded),
                    tooltip: 'Bus actions',
                    padding: EdgeInsets.zero,
                    onSelected: (v) => v == 'edit'
                        ? _saveVehicle(existing: vehicle)
                        : _deleteVehicle(vehicle),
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
      },
    );
  }

  Widget _ridersList(bool canManage) {
    final query = _search.trim().toLowerCase();
    final rows = _riders.where((r) {
      if (query.isEmpty) return true;
      final rider = r as Map<String, dynamic>;
      return '${rider['student_name']} ${rider['route_name']} ${rider['stop_name']}'
          .toLowerCase()
          .contains(query);
    }).toList();

    return Column(
      children: [
        Expanded(
          child: rows.isEmpty
              ? _empty(
                  icon: Icons.airline_seat_recline_normal_rounded,
                  title: _riders.isEmpty
                      ? 'No students on a bus yet'
                      : 'No rider matches that search',
                  body: _riders.isEmpty
                      ? 'Put a student on a route and pick their stop. One live seat per student, so a child is never booked on two buses.'
                      : 'Try another name, route or stop.',
                )
              : EduFlowPagedModuleList(
                  key: const ValueKey('transport-riders-pages'),
                  resetKey: _search,
                  totalItems: rows.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final rider = rows[i] as Map<String, dynamic>;
                    final stop = rider['stop_name']?.toString();
                    return EduFlowModuleCard(
                      child: ServiceRecordTile(
                        leading: CircleAvatar(
                          backgroundColor: Theme.of(context)
                              .colorScheme
                              .primary
                              .withValues(alpha: 0.12),
                          child: Text(
                            _initials(rider['student_name']?.toString()),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                        title: EduFlowRecordTitle(
                            title:
                                rider['student_name']?.toString() ?? 'Student',
                            tag: rider['id'] == null
                                ? null
                                : 'transport-rider-${rider['id']}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                            maxLines: 2),
                        dense: true,
                        subtitle: Text([
                          if (rider['class_name'] != null)
                            '${rider['class_name']}',
                          rider['route_name']?.toString() ?? 'No route',
                          if (stop != null && stop.isNotEmpty) stop,
                        ].join(' · ')),
                        onTap: () async {
                          final action = await showReadOnlyRecord(context,
                              heading: 'Transport rider',
                              titleHeroTag: rider['id'] == null
                                  ? null
                                  : 'transport-rider-${rider['id']}',
                              title: rider['student_name']?.toString() ??
                                  'Student',
                              icon: Icons.airline_seat_recline_normal_rounded,
                              fields: {
                                'Route': rider['route_name'],
                                'Stop': stop,
                                'Direction': _directionLabel(
                                    rider['direction']?.toString())
                              },
                              canEdit: canManage,
                              canDelete: canManage,
                              onEdit: canManage
                                  ? () => _assignRider(existing: rider)
                                  : null,
                              onDelete:
                                  canManage ? () => _removeRider(rider) : null);
                          if (!mounted) return;
                          if (action == RecordPageAction.edit)
                            await _assignRider(existing: rider);
                          if (action == RecordPageAction.delete)
                            await _removeRider(rider);
                        },
                        trailing: canManage
                            ? PopupMenuButton<String>(
                                tooltip: 'Rider actions',
                                icon:
                                    const EduFlowIcon(Icons.more_vert_rounded),
                                onSelected: (v) => v == 'edit'
                                    ? _assignRider(existing: rider)
                                    : _removeRider(rider),
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                      value: 'edit',
                                      child: EduFlowActionLabel(
                                          icon: Icons.swap_horiz_rounded,
                                          label: 'Change route or stop')),
                                  PopupMenuItem(
                                      value: 'remove',
                                      child: EduFlowActionLabel(
                                          icon: Icons.person_remove_outlined,
                                          label: 'Take off the bus')),
                                ],
                              )
                            : null,
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  static String _directionLabel(String? direction) {
    switch (direction) {
      case 'pickup':
        return 'Pickup only';
      case 'drop':
        return 'Drop only';
      default:
        return 'Both ways';
    }
  }

  static String _initials(String? name) {
    final parts = (name ?? '')
        .replaceAll(RegExp(r'\([^)]*\)'), '')
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => !RegExp(r'^\d+$').hasMatch(word))
        .toList();
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }

  Widget _empty({
    required IconData icon,
    required String title,
    required String body,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            EduFlowIcon(icon,
                size: 44, color: isDark ? Colors.white38 : Colors.black26),
            const SizedBox(height: 12),
            Text(title,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(body,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white60 : Colors.black54)),
          ],
        ),
      ),
    );
  }
}
