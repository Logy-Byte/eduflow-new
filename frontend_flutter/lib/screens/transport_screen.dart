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

  Future<void> _openRoute(Map<String, dynamic> route) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => TransportRouteScreen(
        routeId: route['id'] as int,
        routeName: route['name']?.toString() ?? 'Route',
      ),
    ));
    if (!mounted) return;
    await _loadAll();
  }

  // -------------------------------------------------------------- vehicles

  Future<void> _saveVehicle({Map<String, dynamic>? existing}) async {
    final values =
        await showVehicleForm(context, routes: _routes, initial: existing);
    if (values == null) return;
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
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _deleteVehicle(Map<String, dynamic> vehicle) async {
    final ok = await _confirm(
      title: 'Remove this bus?',
      body:
          'Remove ${vehicle['registration']}? Its tracker and position history are removed with it. Students stay on the route and can be given another bus.',
      confirm: 'Remove',
    );
    if (!ok) return;
    try {
      await ApiService().delete('/transport/vehicles/${vehicle['id']}');
      _toast('Bus removed');
      await _loadAll();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  // --------------------------------------------------------------- riders

  Future<void> _assignRider({Map<String, dynamic>? existing}) async {
    if (_routes.isEmpty) {
      _toast('Add a route first, then put students on it.');
      return;
    }
    try {
      final students = await _students();
      if (!mounted) return;
      if (students.isEmpty) {
        _toast('There are no students to put on a bus yet.');
        return;
      }
      final values = await showRiderForm(
        context,
        students: students,
        routes: _routes,
        loadStops: _loadStops,
        initial: existing,
      );
      if (values == null) return;
      await ApiService().post('/transport/assignments', values);
      _toast('Student is on the bus');
      await _loadAll();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _removeRider(Map<String, dynamic> rider) async {
    final ok = await _confirm(
      title: 'Take this student off the bus?',
      body:
          '${rider['student_name'] ?? 'This student'} will no longer ride ${rider['route_name'] ?? 'this route'}.',
      confirm: 'Take off',
    );
    if (!ok) return;
    try {
      await ApiService().delete('/transport/assignments/${rider['id']}');
      _toast('Student taken off the bus');
      await _loadAll();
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Transport',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: 'Reload',
            onPressed: _loadAll,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: canManage && (activeTab == 'Routes' || activeTab == 'Buses' || activeTab == 'Riders')
          ? FloatingActionButton.extended(
              onPressed: () {
                if (activeTab == 'Routes') {
                  _saveRoute();
                } else if (activeTab == 'Buses') {
                  _saveVehicle();
                } else {
                  _assignRider();
                }
              },
              icon: const Icon(Icons.add),
              label: Text(activeTab == 'Routes'
                  ? 'Add route'
                  : activeTab == 'Buses'
                      ? 'Add bus'
                      : 'Add student'),
            )
          : null,
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            EduFlowFilterTabs<String>(
              items: tabs,
              selectedItem: activeTab,
              labelBuilder: (t) => t,
              onSelected: (t) => setState(() => _tab = t),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: activeTab == 'Fees'
                  ? TransportFeeRun(canRun: auth.hasPermission('fees.manage'))
                  : activeTab == 'Live'
                      ? const TransportLiveBoard()
                      : _isLoading
                          ? const Center(child: CircularProgressIndicator())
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
    if (_routes.isEmpty) {
      return _empty(
        icon: Icons.route_rounded,
        title: 'No bus routes yet',
        body: canManage
            ? 'Add the first run: give it a name, the points it starts and ends at, and the monthly fee a rider pays. Stops and students come next.'
            : 'Once a route is added it shows here with its stops and riders.',
      );
    }
    return ListView.separated(
      itemCount: _routes.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final route = _routes[i] as Map<String, dynamic>;
        final fee = route['monthly_fee'] ?? 0;
        return Card(
          child: ListTile(
            onTap: () => _openRoute(route),
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .primary
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.directions_bus_filled_rounded,
                  color: Theme.of(context).colorScheme.primary),
            ),
            title: Text(route['name']?.toString() ?? 'Route',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(
              '${route['stop_count'] ?? 0} stop(s) • ${route['rider_count'] ?? 0} rider(s)'
              '${route['code'] == null ? '' : ' • ${route['code']}'}'
              '${route['start_point'] == null ? '' : '\n${route['start_point']} → ${route['end_point'] ?? 'campus'}'}',
            ),
            isThreeLine: route['start_point'] != null,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text('₹$fee / month',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      )),
                ),
                const SizedBox(width: 4),
                if (canManage)
                  PopupMenuButton<String>(
                    tooltip: 'Route actions',
                    padding: EdgeInsets.zero,
                    onSelected: (v) => v == 'edit'
                        ? _saveRoute(existing: route)
                        : _deleteRoute(route),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _vehiclesList(bool canManage) {
    if (_vehicles.isEmpty) {
      return _empty(
        icon: Icons.directions_bus_rounded,
        title: 'No buses yet',
        body: canManage
            ? 'Add the bus itself: registration, seats, the driver and their phone, then put it on a route.'
            : 'Once a bus is added it shows here with the route it runs.',
      );
    }
    return ListView.separated(
      itemCount: _vehicles.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final vehicle = _vehicles[i] as Map<String, dynamic>;
        final driver = vehicle['driver_name']?.toString();
        final phone = vehicle['driver_phone']?.toString();
        return Card(
          child: ListTile(
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .primary
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.directions_bus_rounded,
                  color: Theme.of(context).colorScheme.primary),
            ),
            title: Text(vehicle['registration']?.toString() ?? 'Bus',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(
              '${vehicle['capacity'] ?? 0} seats • ${_routeName(vehicle['route_id'] as int?)}'
              '${driver == null ? '' : '\nDriver: $driver'}'
              '${phone == null || phone.isEmpty ? '' : ' · $phone'}',
            ),
            isThreeLine: driver != null,
            trailing: canManage
                ? PopupMenuButton<String>(
                    tooltip: 'Bus actions',
                    padding: EdgeInsets.zero,
                    onSelected: (v) => v == 'edit'
                        ? _saveVehicle(existing: vehicle)
                        : _deleteVehicle(vehicle),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'remove', child: Text('Remove')),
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
        TextField(
          decoration: InputDecoration(
            hintText: 'Search by student, route or stop...',
            prefixIcon: const Icon(Icons.search),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onChanged: (v) => setState(() => _search = v),
        ),
        const SizedBox(height: 16),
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
              : ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final rider = rows[i] as Map<String, dynamic>;
                    final stop = rider['stop_name']?.toString();
                    return Card(
                      child: ListTile(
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
                        title: Text(rider['student_name']?.toString() ?? 'Student',
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(
                          '${rider['route_name'] ?? 'No route'}'
                          '${stop == null ? '' : ' • $stop'}'
                          ' • ${_directionLabel(rider['direction']?.toString())}',
                        ),
                        trailing: canManage
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Change route or stop',
                                    icon: const Icon(Icons.swap_horiz_rounded),
                                    onPressed: () =>
                                        _assignRider(existing: rider),
                                  ),
                                  IconButton(
                                    tooltip: 'Take off the bus',
                                    icon: const Icon(Icons.person_remove_outlined),
                                    onPressed: () => _removeRider(rider),
                                  ),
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
    final parts = (name ?? '').trim().split(RegExp(r'\s+'));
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
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon,
                size: 44,
                color: isDark ? Colors.white38 : Colors.black26),
            const SizedBox(height: 12),
            Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.bold)),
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
