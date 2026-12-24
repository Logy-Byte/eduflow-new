import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';
import 'student_form_controls.dart';

/// Add or edit a bus route. Pass [initial] to edit. Returns the values to send,
/// or null if cancelled.
Future<Map<String, dynamic>?> showRouteForm(BuildContext context,
    {Map<String, dynamic>? initial}) {
  return showEduFlowForm<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _RouteForm(initial: initial),
  );
}

/// Add or edit a bus. Pass [routes] so the bus can be put on a run.
Future<Map<String, dynamic>?> showVehicleForm(
  BuildContext context, {
  required List<dynamic> routes,
  Map<String, dynamic>? initial,
}) {
  return showEduFlowForm<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _VehicleForm(routes: routes, initial: initial),
  );
}

/// Add or edit a stop on one route. [nextSequence] places a new stop at the end.
Future<Map<String, dynamic>?> showStopForm(
  BuildContext context, {
  Map<String, dynamic>? initial,
  int nextSequence = 1,
}) {
  return showEduFlowForm<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _StopForm(initial: initial, nextSequence: nextSequence),
  );
}

/// Put a student on a bus: which route, which stop, and which way they ride.
///
/// Pass [fixedRouteId] and [fixedRouteStops] from the route screen so the route
/// is not a choice there; leave them out to pick a route here.
Future<Map<String, dynamic>?> showRiderForm(
  BuildContext context, {
  required List<dynamic> students,
  required List<dynamic> routes,
  required Future<List<dynamic>> Function(int routeId) loadStops,
  int? fixedRouteId,
  List<dynamic>? fixedRouteStops,
  Map<String, dynamic>? initial,
}) {
  return showEduFlowForm<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _RiderForm(
      students: students,
      routes: routes,
      loadStops: loadStops,
      fixedRouteId: fixedRouteId,
      fixedRouteStops: fixedRouteStops,
      initial: initial,
    ),
  );
}

String? _requiredText(String? v, String message) =>
    (v == null || v.trim().isEmpty) ? message : null;

class _RouteForm extends StatefulWidget {
  final Map<String, dynamic>? initial;
  const _RouteForm({this.initial});

  @override
  State<_RouteForm> createState() => _RouteFormState();
}

class _RouteFormState extends State<_RouteForm> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _name =
      TextEditingController(text: widget.initial?['name']?.toString() ?? '');
  late final TextEditingController _code =
      TextEditingController(text: widget.initial?['code']?.toString() ?? '');
  late final TextEditingController _start = TextEditingController(
      text: widget.initial?['start_point']?.toString() ?? '');
  late final TextEditingController _end = TextEditingController(
      text: widget.initial?['end_point']?.toString() ?? '');
  late final TextEditingController _fee =
      TextEditingController(text: _numberText(widget.initial?['monthly_fee']));

  static String _numberText(dynamic value) {
    if (value == null) return '';
    final n = value is num ? value : num.tryParse(value.toString());
    if (n == null || n == 0) return '';
    return n == n.roundToDouble() ? n.toInt().toString() : n.toString();
  }

  @override
  void dispose() {
    for (final c in [_name, _code, _start, _end, _fee]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    final fee = num.tryParse(_fee.text.trim());
    final valid = _name.text.trim().isNotEmpty &&
        (_fee.text.trim().isEmpty || (fee != null && fee.isFinite && fee >= 0));
    final dirty = _name.text != (widget.initial?['name']?.toString() ?? '') ||
        _code.text != (widget.initial?['code']?.toString() ?? '') ||
        _start.text != (widget.initial?['start_point']?.toString() ?? '') ||
        _end.text != (widget.initial?['end_point']?.toString() ?? '') ||
        _fee.text != _numberText(widget.initial?['monthly_fee']);
    return EduFlowDirtyGuard(
        dirty: dirty,
        child: EduFlowFormSheet(
          title: editing ? 'Edit route' : 'Add route',
          subtitle:
              'A bus run with its stops, and what a rider pays each month',
          icon: Icons.route_rounded,
          body: Form(
            key: _key,
            onChanged: () => setState(() {}),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Route name', required: true),
                    hintText: 'e.g. Kukatpally - Campus',
                    prefixIcon: EduFlowIcon(Icons.alt_route_rounded, size: 20),
                  ),
                  validator: (v) => _requiredText(v, 'Enter a route name'),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Route code (optional)',
                    hintText: 'e.g. R-04',
                    prefixIcon: EduFlowIcon(Icons.tag_rounded, size: 20),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _start,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Starts at (optional)',
                    hintText: 'e.g. KPHB Colony',
                    prefixIcon:
                        EduFlowIcon(Icons.trip_origin_rounded, size: 20),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _end,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Ends at (optional)',
                    hintText: 'e.g. Main campus gate',
                    prefixIcon: EduFlowIcon(Icons.place_rounded, size: 20),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _fee,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Monthly fee (₹)',
                    hintText: 'e.g. 1500',
                    prefixIcon:
                        EduFlowIcon(Icons.currency_rupee_rounded, size: 20),
                  ),
                  validator: (v) {
                    final text = (v ?? '').trim();
                    if (text.isEmpty) return null;
                    final n = num.tryParse(text);
                    if (n == null || !n.isFinite || n < 0)
                      return 'Enter a monthly fee of 0 or more';
                    return null;
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              icon: EduFlowIcon(
                  editing ? Icons.save_outlined : Icons.add_rounded),
              onPressed: !valid
                  ? null
                  : () {
                      if (!_key.currentState!.validate()) return;
                      String? opt(TextEditingController c) =>
                          c.text.trim().isEmpty ? null : c.text.trim();
                      final feeText = _fee.text.trim();
                      Navigator.pop(context, {
                        'name': _name.text.trim(),
                        'code': opt(_code),
                        'start_point': opt(_start),
                        'end_point': opt(_end),
                        'monthly_fee':
                            feeText.isEmpty ? 0 : num.parse(feeText).toDouble(),
                      });
                    },
              label: Text(editing ? 'Save' : 'Add route'),
            ),
          ],
        ));
  }
}

class _VehicleForm extends StatefulWidget {
  final List<dynamic> routes;
  final Map<String, dynamic>? initial;
  const _VehicleForm({required this.routes, this.initial});

  @override
  State<_VehicleForm> createState() => _VehicleFormState();
}

class _VehicleFormState extends State<_VehicleForm> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _registration = TextEditingController(
      text: widget.initial?['registration']?.toString() ?? '');
  late final TextEditingController _capacity = TextEditingController(
      text: widget.initial?['capacity']?.toString() ?? '40');
  late final TextEditingController _driver = TextEditingController(
      text: widget.initial?['driver_name']?.toString() ?? '');
  late final TextEditingController _driverPhone = TextEditingController(
      text: widget.initial?['driver_phone']?.toString() ?? '');
  late final TextEditingController _attendant = TextEditingController(
      text: widget.initial?['attendant_name']?.toString() ?? '');
  late int? _routeId = widget.initial?['route_id'] as int?;

  @override
  void initState() {
    super.initState();
    // A bus can point at a route that has since been retired; drop that choice.
    final known =
        widget.routes.map((r) => (r as Map<String, dynamic>)['id']).toSet();
    if (_routeId != null && !known.contains(_routeId)) _routeId = null;
  }

  @override
  void dispose() {
    for (final c in [
      _registration,
      _capacity,
      _driver,
      _driverPhone,
      _attendant
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    final capacity = int.tryParse(_capacity.text.trim());
    final valid = _registration.text.trim().isNotEmpty &&
        capacity != null &&
        capacity >= 1 &&
        capacity <= 200;
    final dirty = _registration.text !=
            (widget.initial?['registration']?.toString() ?? '') ||
        _capacity.text != (widget.initial?['capacity']?.toString() ?? '40') ||
        _driver.text != (widget.initial?['driver_name']?.toString() ?? '') ||
        _driverPhone.text !=
            (widget.initial?['driver_phone']?.toString() ?? '') ||
        _attendant.text !=
            (widget.initial?['attendant_name']?.toString() ?? '') ||
        _routeId != widget.initial?['route_id'];
    return EduFlowDirtyGuard(
        dirty: dirty,
        child: EduFlowFormSheet(
          title: editing ? 'Edit bus' : 'Add bus',
          subtitle: 'The vehicle that runs a route, and who drives it',
          icon: Icons.directions_bus_rounded,
          body: Form(
            key: _key,
            onChanged: () => setState(() {}),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _registration,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    label:
                        StudentFormLabel('Registration number', required: true),
                    hintText: 'e.g. TS09EA1234',
                    prefixIcon: EduFlowIcon(Icons.badge_outlined, size: 20),
                  ),
                  validator: (v) =>
                      _requiredText(v, 'Enter the registration number'),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _capacity,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Seats', required: true),
                    hintText: 'e.g. 40',
                    prefixIcon: EduFlowIcon(Icons.event_seat_rounded, size: 20),
                  ),
                  validator: (v) {
                    final n = int.tryParse((v ?? '').trim());
                    return (n == null || n < 1 || n > 200)
                        ? 'Enter a seat count from 1 to 200'
                        : null;
                  },
                ),
                const SizedBox(height: 14),
                EduFlowSearchSelect<int?>(
                  value: _routeId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Route (optional)',
                    prefixIcon: EduFlowIcon(Icons.route_rounded, size: 20),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Not on a route yet'),
                    ),
                    ...widget.routes.map((r) {
                      final route = r as Map<String, dynamic>;
                      return DropdownMenuItem<int?>(
                        value: route['id'] as int,
                        child: Text(route['name']?.toString() ?? 'Route'),
                      );
                    }),
                  ],
                  onChanged: (v) => setState(() => _routeId = v),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _driver,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Driver name (optional)',
                    prefixIcon:
                        EduFlowIcon(Icons.person_outline_rounded, size: 20),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _driverPhone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Driver phone (optional)',
                    prefixIcon: EduFlowIcon(Icons.call_outlined, size: 20),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _attendant,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Attendant name (optional)',
                    prefixIcon:
                        EduFlowIcon(Icons.support_agent_rounded, size: 20),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              icon: EduFlowIcon(
                  editing ? Icons.save_outlined : Icons.add_rounded),
              onPressed: !valid
                  ? null
                  : () {
                      if (!_key.currentState!.validate()) return;
                      String? opt(TextEditingController c) =>
                          c.text.trim().isEmpty ? null : c.text.trim();
                      Navigator.pop(context, {
                        'registration': _registration.text.trim(),
                        'capacity': int.parse(_capacity.text.trim()),
                        'route_id': _routeId,
                        'driver_name': opt(_driver),
                        'driver_phone': opt(_driverPhone),
                        'attendant_name': opt(_attendant),
                      });
                    },
              label: Text(editing ? 'Save' : 'Add bus'),
            ),
          ],
        ));
  }
}

class _StopForm extends StatefulWidget {
  final Map<String, dynamic>? initial;
  final int nextSequence;
  const _StopForm({this.initial, this.nextSequence = 1});

  @override
  State<_StopForm> createState() => _StopFormState();
}

class _StopFormState extends State<_StopForm> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _name =
      TextEditingController(text: widget.initial?['name']?.toString() ?? '');
  late final TextEditingController _sequence = TextEditingController(
      text: (widget.initial?['sequence'] ?? widget.nextSequence).toString());
  late final TextEditingController _pickup = TextEditingController(
      text: widget.initial?['pickup_time']?.toString() ?? '');
  late final TextEditingController _drop = TextEditingController(
      text: widget.initial?['drop_time']?.toString() ?? '');
  late final TextEditingController _fee = TextEditingController(
      text: widget.initial?['monthly_fee'] == null
          ? ''
          : widget.initial!['monthly_fee'].toString());

  @override
  void dispose() {
    for (final c in [_name, _sequence, _pickup, _drop, _fee]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickTime(TextEditingController controller) async {
    final parts = controller.text.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? 7,
      minute: int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null) return;
    final hh = picked.hour.toString().padLeft(2, '0');
    final mm = picked.minute.toString().padLeft(2, '0');
    setState(() => controller.text = '$hh:$mm');
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    final seq = int.tryParse(_sequence.text.trim());
    final fee = num.tryParse(_fee.text.trim());
    final valid = _name.text.trim().isNotEmpty &&
        seq != null &&
        seq >= 1 &&
        seq <= 200 &&
        (_fee.text.trim().isEmpty || (fee != null && fee.isFinite && fee >= 0));
    final dirty = _name.text != (widget.initial?['name']?.toString() ?? '') ||
        _sequence.text !=
            (widget.initial?['sequence'] ?? widget.nextSequence).toString() ||
        _pickup.text != (widget.initial?['pickup_time']?.toString() ?? '') ||
        _drop.text != (widget.initial?['drop_time']?.toString() ?? '') ||
        _fee.text != (widget.initial?['monthly_fee']?.toString() ?? '');
    return EduFlowDirtyGuard(
        dirty: dirty,
        child: EduFlowFormSheet(
          title: editing ? 'Edit stop' : 'Add stop',
          subtitle: 'Where the bus stops, in order, and when',
          icon: Icons.pin_drop_rounded,
          body: Form(
            key: _key,
            onChanged: () => setState(() {}),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Stop name', required: true),
                    hintText: 'e.g. KPHB 9th Phase',
                    prefixIcon: EduFlowIcon(Icons.place_outlined, size: 20),
                  ),
                  validator: (v) => _requiredText(v, 'Enter a stop name'),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _sequence,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    label:
                        StudentFormLabel('Order on the route', required: true),
                    hintText: '1 is the first stop',
                    prefixIcon: EduFlowIcon(Icons.format_list_numbered_rounded,
                        size: 20),
                  ),
                  validator: (v) {
                    final n = int.tryParse((v ?? '').trim());
                    return (n == null || n < 1 || n > 200)
                        ? 'Enter a stop order from 1 to 200'
                        : null;
                  },
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _pickup,
                        readOnly: true,
                        onTap: () => _pickTime(_pickup),
                        decoration: const InputDecoration(
                          labelText: 'Pickup time',
                          hintText: '07:15',
                          prefixIcon:
                              EduFlowIcon(Icons.wb_twilight_rounded, size: 20),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _drop,
                        readOnly: true,
                        onTap: () => _pickTime(_drop),
                        decoration: const InputDecoration(
                          labelText: 'Drop time',
                          hintText: '16:10',
                          prefixIcon:
                              EduFlowIcon(Icons.nightlight_round, size: 20),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _fee,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Fee for this stop (₹, optional)',
                    hintText: 'Leave blank to use the route fee',
                    prefixIcon:
                        EduFlowIcon(Icons.currency_rupee_rounded, size: 20),
                  ),
                  validator: (v) {
                    final text = (v ?? '').trim();
                    if (text.isEmpty) return null;
                    final n = num.tryParse(text);
                    if (n == null || !n.isFinite || n < 0)
                      return 'Enter a fee of 0 or more';
                    return null;
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              icon: EduFlowIcon(
                  editing ? Icons.save_outlined : Icons.add_rounded),
              onPressed: !valid
                  ? null
                  : () {
                      if (!_key.currentState!.validate()) return;
                      final feeText = _fee.text.trim();
                      Navigator.pop(context, {
                        'name': _name.text.trim(),
                        'sequence': int.parse(_sequence.text.trim()),
                        'pickup_time': _pickup.text.trim().isEmpty
                            ? null
                            : _pickup.text.trim(),
                        'drop_time': _drop.text.trim().isEmpty
                            ? null
                            : _drop.text.trim(),
                        'monthly_fee': feeText.isEmpty
                            ? null
                            : num.parse(feeText).toDouble(),
                      });
                    },
              label: Text(editing ? 'Save' : 'Add stop'),
            ),
          ],
        ));
  }
}

class _RiderForm extends StatefulWidget {
  final List<dynamic> students;
  final List<dynamic> routes;
  final Future<List<dynamic>> Function(int routeId) loadStops;
  final int? fixedRouteId;
  final List<dynamic>? fixedRouteStops;
  final Map<String, dynamic>? initial;

  const _RiderForm({
    required this.students,
    required this.routes,
    required this.loadStops,
    this.fixedRouteId,
    this.fixedRouteStops,
    this.initial,
  });

  @override
  State<_RiderForm> createState() => _RiderFormState();
}

class _RiderFormState extends State<_RiderForm> {
  final _key = GlobalKey<FormState>();
  Map<String, dynamic>? _student;
  late int? _routeId =
      widget.fixedRouteId ?? widget.initial?['route_id'] as int?;
  int? _stopId;
  late String _direction = widget.initial?['direction']?.toString() ?? 'both';
  List<dynamic> _stops = [];
  bool _loadingStops = false;

  @override
  void initState() {
    super.initState();
    if (widget.fixedRouteStops != null) {
      _stops = widget.fixedRouteStops!;
    } else if (_routeId != null) {
      _loadStops(_routeId!);
    }
    final initialStudentId = widget.initial?['student_id'];
    if (initialStudentId != null) {
      for (final s in widget.students) {
        if ((s as Map<String, dynamic>)['id'] == initialStudentId) {
          _student = s;
          break;
        }
      }
    }
    _stopId = widget.initial?['stop_id'] as int?;
  }

  Future<void> _loadStops(int routeId) async {
    setState(() => _loadingStops = true);
    try {
      final stops = await widget.loadStops(routeId);
      if (!mounted || routeId != _routeId) return;
      setState(() {
        _stops = stops;
        _loadingStops = false;
        if (!_stops.any((s) => (s as Map<String, dynamic>)['id'] == _stopId)) {
          _stopId = null;
        }
      });
    } catch (_) {
      if (!mounted || routeId != _routeId) return;
      setState(() {
        _stops = [];
        _loadingStops = false;
      });
    }
  }

  String _studentLabel(Map<String, dynamic> s) {
    final cls = s['class_name']?.toString();
    final name = s['full_name']?.toString() ?? 'Student';
    return cls == null || cls.isEmpty ? name : '$name · $cls';
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    final valid = _student != null && _routeId != null && !_loadingStops;
    final dirty = _student?['id'] != widget.initial?['student_id'] ||
        _routeId != (widget.fixedRouteId ?? widget.initial?['route_id']) ||
        _stopId != widget.initial?['stop_id'] ||
        _direction != (widget.initial?['direction']?.toString() ?? 'both');
    return EduFlowDirtyGuard(
        dirty: dirty,
        child: EduFlowFormSheet(
          title:
              editing ? 'Change this student’s bus' : 'Put a student on a bus',
          subtitle:
              'One live seat per student: a new assignment replaces the old one',
          icon: Icons.airline_seat_recline_normal_rounded,
          body: Form(
            key: _key,
            onChanged: () => setState(() {}),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                EduFlowSearchSelect<Map<String, dynamic>>(
                  value: _student,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Student', required: true),
                    prefixIcon:
                        EduFlowIcon(Icons.person_search_rounded, size: 20),
                  ),
                  items: [
                    for (final raw in widget.students)
                      DropdownMenuItem<Map<String, dynamic>>(
                        value: raw as Map<String, dynamic>,
                        child: Text(_studentLabel(raw)),
                      ),
                  ],
                  onChanged:
                      editing ? null : (s) => setState(() => _student = s),
                  validator: (v) => v == null ? 'Pick the student' : null,
                  searchLabelBuilder: (item) =>
                      "${_studentLabel(item.value!)} ${item.value!['admission_number'] ?? ''}",
                ),
                const SizedBox(height: 14),
                EduFlowSearchSelect<int>(
                  value: _routeId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Route', required: true),
                    prefixIcon: EduFlowIcon(Icons.route_rounded, size: 20),
                  ),
                  items: widget.routes.map((r) {
                    final route = r as Map<String, dynamic>;
                    return DropdownMenuItem<int>(
                      value: route['id'] as int,
                      child: Text(route['name']?.toString() ?? 'Route'),
                    );
                  }).toList(),
                  onChanged: widget.fixedRouteId != null
                      ? null
                      : (v) {
                          setState(() {
                            _routeId = v;
                            _stopId = null;
                            _stops = [];
                          });
                          if (v != null) _loadStops(v);
                        },
                  validator: (v) => v == null ? 'Pick the route' : null,
                ),
                const SizedBox(height: 14),
                EduFlowSearchSelect<int?>(
                  value: _stopId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Stop (optional)',
                    prefixIcon:
                        const EduFlowIcon(Icons.pin_drop_outlined, size: 20),
                    helperText: _loadingStops ? 'Loading stops…' : null,
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('No stop yet'),
                    ),
                    ..._stops.map((s) {
                      final stop = s as Map<String, dynamic>;
                      final time = stop['pickup_time']?.toString();
                      final name = stop['name']?.toString() ?? 'Stop';
                      return DropdownMenuItem<int?>(
                        value: stop['id'] as int,
                        child: Text(time == null || time.isEmpty
                            ? name
                            : '$name · $time'),
                      );
                    }),
                  ],
                  onChanged: (v) => setState(() => _stopId = v),
                ),
                const SizedBox(height: 14),
                EduFlowSearchSelect<String>(
                  value: _direction,
                  decoration: const InputDecoration(
                    labelText: 'Rides',
                    prefixIcon: EduFlowIcon(Icons.swap_horiz_rounded, size: 20),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'both', child: Text('Both ways')),
                    DropdownMenuItem(
                        value: 'pickup', child: Text('Pickup only')),
                    DropdownMenuItem(value: 'drop', child: Text('Drop only')),
                  ],
                  onChanged: (v) => setState(() => _direction = v ?? 'both'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              icon: EduFlowIcon(
                  editing ? Icons.save_outlined : Icons.add_rounded),
              onPressed: !valid
                  ? null
                  : () {
                      if (!_key.currentState!.validate()) return;
                      Navigator.pop(context, {
                        'student_id': _student!['id'],
                        'route_id': _routeId,
                        'stop_id': _stopId,
                        'direction': _direction,
                      });
                    },
              label: Text(editing ? 'Save' : 'Assign'),
            ),
          ],
        ));
  }
}
