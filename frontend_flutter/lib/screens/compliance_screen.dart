import '../core/responsive_layout.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/eduflow_spring_switch.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_scroll_fab.dart';
import '../widgets/eduflow_icon.dart';
import '../widgets/eduflow_field_glyph.dart';
import '../widgets/eduflow_search_select.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../core/save_text_file.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';

/// Compliance: the school's UDISE+ figures and the returns a board asks for.
///
/// UDISE+ is filed in the ministry's portal, not here. This screen holds the
/// figures, counts what EduFlow already knows, and hands them over in the DCF's
/// question order so a person can copy them in without hunting.
class ComplianceScreen extends StatefulWidget {
  const ComplianceScreen({super.key});

  @override
  State<ComplianceScreen> createState() => _ComplianceScreenState();
}

class _ComplianceScreenState extends State<ComplianceScreen> {
  static const _tabs = ['School profile', 'UDISE+ export', 'Board return'];

  static const _categories = {
    1: 'Primary only (1-5)',
    2: 'Upper primary with 1-8',
    3: 'Higher secondary with 1-12',
    4: 'Upper primary only (6-8)',
    5: 'Higher secondary with 6-12',
    6: 'Secondary with 1-10',
    7: 'Secondary with 6-10',
    8: 'Secondary only (9-10)',
    10: 'Higher secondary with 9-12',
    11: 'Hr. Sec. / Jr. college only (11-12)',
  };

  String _tab = 'School profile';
  bool _isLoading = true;
  bool _saving = false;
  bool _downloading = false;
  Map<String, dynamic> _profile = {};
  Map<String, dynamic> _rollup = {};
  Map<String, dynamic> _coverage = {};

  final _udiseCode = TextEditingController();
  final _state = TextEditingController();
  final _district = TextEditingController();
  final _block = TextEditingController();
  final _address = TextEditingController();
  final _pin = TextEditingController();
  final _crc = TextEditingController();
  final _hosName = TextEditingController();
  final _hosMobile = TextEditingController();
  final _affiliation = TextEditingController();
  final _medium = TextEditingController();
  final _yearEstablished = TextEditingController();
  final _latitude = TextEditingController();
  final _longitude = TextEditingController();
  final _classroomsTotal = TextEditingController();
  final _classroomsGood = TextEditingController();
  final _classroomsMinor = TextEditingController();
  final _classroomsMajor = TextEditingController();
  final _toiletsBoys = TextEditingController();
  final _toiletsBoysFunctional = TextEditingController();
  final _toiletsGirls = TextEditingController();
  final _toiletsGirlsFunctional = TextEditingController();
  final _toiletsCwsn = TextEditingController();
  final _computers = TextEditingController();
  final _buildingBlocks = TextEditingController();

  String? _locationType;
  String? _managementGroup;
  String? _board;
  String? _buildingStatus;
  String? _boundaryWall;
  String? _electricity;
  String? _drinkingWater;
  int? _schoolCategory;
  bool? _library;
  bool? _ictLab;
  bool? _internet;
  bool? _playground;
  bool? _ramp;
  bool? _furniture;

  List<TextEditingController> get _controllers => [
        _udiseCode,
        _state,
        _district,
        _block,
        _address,
        _pin,
        _crc,
        _hosName,
        _hosMobile,
        _affiliation,
        _medium,
        _yearEstablished,
        _latitude,
        _longitude,
        _classroomsTotal,
        _classroomsGood,
        _classroomsMinor,
        _classroomsMajor,
        _toiletsBoys,
        _toiletsBoysFunctional,
        _toiletsGirls,
        _toiletsGirlsFunctional,
        _toiletsCwsn,
        _computers,
        _buildingBlocks,
      ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        ApiService().get('/compliance/udise/profile'),
        ApiService().get('/compliance/udise/rollup'),
        ApiService().get('/compliance/udise/coverage'),
      ]);
      if (!mounted) return;
      setState(() {
        _profile = results[0] is Map<String, dynamic>
            ? results[0] as Map<String, dynamic>
            : {};
        _rollup = results[1] is Map<String, dynamic>
            ? results[1] as Map<String, dynamic>
            : {};
        _coverage = results[2] is Map<String, dynamic>
            ? results[2] as Map<String, dynamic>
            : {};
        _fillFromProfile();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _toast(friendlyError(e));
    }
  }

  void _fillFromProfile() {
    String text(String key) => _profile[key]?.toString() ?? '';
    _udiseCode.text = text('udise_code');
    _state.text = text('state');
    _district.text = text('district');
    _block.text = text('block');
    _address.text = text('address');
    _pin.text = text('pin_code');
    _crc.text = text('crc_name');
    _hosName.text = text('hos_name');
    _hosMobile.text = text('hos_mobile');
    _affiliation.text = text('affiliation_number');
    _medium.text = text('medium_of_instruction');
    _yearEstablished.text = text('year_established');
    _latitude.text = text('latitude');
    _longitude.text = text('longitude');
    _classroomsTotal.text = text('classrooms_total');
    _classroomsGood.text = text('classrooms_good');
    _classroomsMinor.text = text('classrooms_minor_repair');
    _classroomsMajor.text = text('classrooms_major_repair');
    _toiletsBoys.text = text('toilets_boys');
    _toiletsBoysFunctional.text = text('toilets_boys_functional');
    _toiletsGirls.text = text('toilets_girls');
    _toiletsGirlsFunctional.text = text('toilets_girls_functional');
    _toiletsCwsn.text = text('toilets_cwsn');
    _computers.text = text('computers_total');
    _buildingBlocks.text = text('building_blocks');
    _locationType = _profile['location_type']?.toString();
    _managementGroup = _profile['management_group']?.toString();
    _board = _profile['board']?.toString();
    _buildingStatus = _profile['building_status']?.toString();
    _boundaryWall = _profile['boundary_wall']?.toString();
    _electricity = _profile['electricity']?.toString();
    _drinkingWater = _profile['drinking_water']?.toString();
    _schoolCategory = _profile['school_category'] is int
        ? _profile['school_category'] as int
        : int.tryParse(_profile['school_category']?.toString() ?? '');
    bool? flag(String key) =>
        _profile[key] is bool ? _profile[key] as bool : null;
    _library = flag('library');
    _ictLab = flag('ict_lab');
    _internet = flag('internet');
    _playground = flag('playground');
    _ramp = flag('ramp');
    _furniture = flag('furniture_for_all');
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  int? _int(TextEditingController controller) {
    final text = controller.text.trim();
    if (text.isEmpty) return null;
    return int.tryParse(text);
  }

  Future<bool> _save() async {
    final body = <String, dynamic>{
      'udise_code': _udiseCode.text.trim(),
      'state': _state.text.trim(),
      'district': _district.text.trim(),
      'block': _block.text.trim(),
      'address': _address.text.trim(),
      'pin_code': _pin.text.trim(),
      'crc_name': _crc.text.trim(),
      'hos_name': _hosName.text.trim(),
      'hos_mobile': _hosMobile.text.trim(),
      'affiliation_number': _affiliation.text.trim(),
      'medium_of_instruction': _medium.text.trim(),
      if (_locationType != null) 'location_type': _locationType,
      if (_managementGroup != null) 'management_group': _managementGroup,
      if (_board != null) 'board': _board,
      if (_buildingStatus != null) 'building_status': _buildingStatus,
      if (_boundaryWall != null) 'boundary_wall': _boundaryWall,
      if (_electricity != null) 'electricity': _electricity,
      if (_drinkingWater != null) 'drinking_water': _drinkingWater,
      if (_schoolCategory != null) 'school_category': _schoolCategory,
      if (_library != null) 'library': _library,
      if (_ictLab != null) 'ict_lab': _ictLab,
      if (_internet != null) 'internet': _internet,
      if (_playground != null) 'playground': _playground,
      if (_ramp != null) 'ramp': _ramp,
      if (_furniture != null) 'furniture_for_all': _furniture,
    };
    final numbers = {
      'year_established': _int(_yearEstablished),
      'latitude': double.tryParse(_latitude.text.trim()),
      'longitude': double.tryParse(_longitude.text.trim()),
      'building_blocks': _int(_buildingBlocks),
      'classrooms_total': _int(_classroomsTotal),
      'classrooms_good': _int(_classroomsGood),
      'classrooms_minor_repair': _int(_classroomsMinor),
      'classrooms_major_repair': _int(_classroomsMajor),
      'toilets_boys': _int(_toiletsBoys),
      'toilets_boys_functional': _int(_toiletsBoysFunctional),
      'toilets_girls': _int(_toiletsGirls),
      'toilets_girls_functional': _int(_toiletsGirlsFunctional),
      'toilets_cwsn': _int(_toiletsCwsn),
      'computers_total': _int(_computers),
    };
    numbers.forEach((key, value) {
      if (value != null) body[key] = value;
    });

    setState(() => _saving = true);
    try {
      final res = await ApiService().put('/compliance/udise/profile', body);
      if (!mounted) return false;
      setState(() {
        _profile = res is Map<String, dynamic> ? res : _profile;
        _fillFromProfile();
      });
      _toast('Profile saved');
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editProfile() async {
    final saved = await showEduFlowModal<bool>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      builder: (sheetContext) => StatefulBuilder(
        builder: (_, refresh) => PopScope(
          canPop: !_saving,
          child: EduFlowFormSheet(
            title: 'Edit school profile',
            subtitle: 'UDISE+ school identity, facilities and board details',
            icon: Icons.edit_outlined,
            onClose: () {
              if (!_saving) Navigator.pop(sheetContext, false);
            },
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: _profileFields(
                  true, Theme.of(sheetContext).brightness == Brightness.dark,
                  () {
                if (sheetContext.mounted) refresh(() {});
              }),
            ),
            actions: [
              TextButton(
                  onPressed:
                      _saving ? null : () => Navigator.pop(sheetContext, false),
                  child: const Text('Cancel')),
              FilledButton.icon(
                onPressed: _saving
                    ? null
                    : () async {
                        final saving = _save();
                        refresh(() {});
                        final ok = await saving;
                        if (!sheetContext.mounted) return;
                        if (ok) {
                          Navigator.pop(sheetContext, true);
                        } else {
                          refresh(() {});
                        }
                      },
                icon: const EduFlowIcon(Icons.save_outlined, size: 18),
                label: Text(_saving ? 'Saving' : 'Save profile'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (saved != true) setState(_fillFromProfile);
  }

  Future<void> _download(String path, String filename) async {
    setState(() => _downloading = true);
    try {
      final csv = await ApiService().getText(path);
      final saved = await saveTextFile(filename, csv);
      if (!mounted) return;
      _toast('Saved $saved');
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  String get _stamp => DateTime.now().toIso8601String().split('T').first;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canEdit = auth.hasPermission('settings.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'Compliance',
      maxContentWidth: EduFlowResponsive.recordMaxWidth,
      subtitle: 'UDISE+ figures and the board return',
      icon: Icons.verified_rounded,
      onReload: _load,
      refreshEnabled: !_isLoading && !_saving && !_downloading,
      floatingActionButton: _tab == 'School profile' && canEdit
          ? EduFlowAdaptiveFab(
              onPressed: _saving ? null : _editProfile,
              icon: const EduFlowIcon(Icons.edit_outlined),
              label: const Text('Edit profile'),
            )
          : null,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            EduFlowFilterTabs<String>(
              items: _tabs,
              selectedItem: _tab,
              labelBuilder: (t) => t,
              onSelected: (t) => setState(() => _tab = t),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _isLoading
                  ? const Center(child: EduFlowLoadingIndicator())
                  : _tab == 'School profile'
                      ? _profileTab(false, isDark)
                      : _tab == 'UDISE+ export'
                          ? _exportTab(isDark)
                          : _boardTab(isDark),
            ),
          ],
        ),
      ),
    );
  }

  Widget _note(String text, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        style: TextStyle(
            fontSize: 12, color: isDark ? Colors.white60 : Colors.black54),
      ),
    );
  }

  Widget _section(String title) {
    return Padding(
      key: ValueKey('compliance-section-$title'),
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(title,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
    );
  }

  Widget _field(TextEditingController controller, String label,
      {TextInputType? keyboard, bool enabled = true, String? hint}) {
    if (!enabled) return _detailRow(label, controller.text);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controller,
        enabled: enabled,
        keyboardType: keyboard,
        decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            prefixIcon: EduFlowFieldGlyph(label)),
      ),
    );
  }

  Widget _dropdown<T>(String label, T? value, Map<T, String> options,
      void Function(T?) onChanged,
      {bool enabled = true}) {
    if (!enabled) return _detailRow(label, options[value] ?? value?.toString());
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: EduFlowSearchSelect<T>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(
            labelText: label, prefixIcon: EduFlowFieldGlyph(label)),
        items: options.entries
            .map((entry) =>
                DropdownMenuItem<T>(value: entry.key, child: Text(entry.value)))
            .toList(),
        onChanged: enabled ? onChanged : null,
      ),
    );
  }

  Widget _flag(String label, bool? value, void Function(bool?) onChanged,
      {bool enabled = true}) {
    if (!enabled)
      return _detailRow(
          label,
          value == null
              ? null
              : value
                  ? 'Yes'
                  : 'No');
    return EduFlowSpringSwitchTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(label, style: const TextStyle(fontSize: 13)),
      value: value ?? false,
      onChanged: enabled ? (v) => onChanged(v) : null,
    );
  }

  Widget _detailRow(String label, String? value) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          EduFlowFieldGlyph(label, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(label,
                    style: theme.textTheme.labelMedium
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                const SizedBox(height: 4),
                SelectableText(
                    value == null || value.trim().isEmpty ? '—' : value,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600)),
              ])),
        ],
      ),
    );
  }

  Widget _profileTab(bool canEdit, bool isDark) {
    final fields = _profileFields(canEdit, isDark, () {});
    final sections = <List<Widget>>[];
    for (final field in fields.skip(2)) {
      if (sections.isEmpty ||
          (field.key is ValueKey<String> &&
              (field.key as ValueKey<String>)
                  .value
                  .startsWith('compliance-section-'))) {
        sections.add([]);
      }
      sections.last.add(field);
    }
    return EduFlowModuleListView(
        key: const ValueKey('compliance-profile'),
        children: [
          ...fields.take(2),
          for (final section in sections) ...[
            const SizedBox(height: 12),
            EduFlowCard(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: section)),
          ],
        ]);
  }

  List<Widget> _profileFields(bool canEdit, bool isDark, VoidCallback refresh) {
    void update(VoidCallback change) {
      setState(change);
      refresh();
    }

    final enrolment =
        _rollup['enrolment'] is Map ? _rollup['enrolment'] as Map : const {};
    final staff = _rollup['staff'] is Map ? _rollup['staff'] as Map : const {};
    final totals =
        enrolment['totals'] is Map ? enrolment['totals'] as Map : const {};
    return [
      _note(
        'The UDISE+ Data Capture Format is filed in the ministry\'s portal. These are the figures it asks for that EduFlow can hold; the export tab gives them in the DCF\'s question order.',
        isDark,
      ),
      EduFlowModuleCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Counted from your records',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 24,
                runSpacing: 14,
                children: [
                  for (final (label, value) in <(String, dynamic)>[
                    ('Enrolment', totals['total']),
                    ('Staff records', staff['total']),
                    ('Teaching staff', staff['teaching']),
                    ('With B.Ed.', staff['with_bed']),
                  ])
                    Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(value?.toString() ?? 'Not available',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800)),
                          Text(label,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant)),
                        ]),
                ],
              ),
            ],
          ),
        ),
      ),
      _section('School identity'),
      _field(_udiseCode, 'UDISE code', enabled: canEdit),
      Row(children: [
        Expanded(child: _field(_state, 'State', enabled: canEdit)),
        const SizedBox(width: 12),
        Expanded(child: _field(_district, 'District', enabled: canEdit)),
      ]),
      Row(children: [
        Expanded(child: _field(_block, 'UDISE+ block', enabled: canEdit)),
        const SizedBox(width: 12),
        Expanded(
            child: _field(_pin, 'PIN code',
                enabled: canEdit, keyboard: TextInputType.number)),
      ]),
      _dropdown<String>(
          'Location',
          _locationType,
          const {'rural': 'Rural', 'urban': 'Urban'},
          (v) => update(() => _locationType = v),
          enabled: canEdit),
      _field(_address, 'Address', enabled: canEdit),
      _field(_crc, 'Cluster resource centre', enabled: canEdit),
      Row(children: [
        Expanded(
            child: _field(_latitude, 'Latitude',
                enabled: canEdit, keyboard: TextInputType.number)),
        const SizedBox(width: 12),
        Expanded(
            child: _field(_longitude, 'Longitude',
                enabled: canEdit, keyboard: TextInputType.number)),
      ]),
      _section('Head of school'),
      _field(_hosName, 'Name', enabled: canEdit),
      _field(_hosMobile, 'Mobile',
          enabled: canEdit, keyboard: TextInputType.phone),
      _section('Management and category'),
      _dropdown<String>(
          'Management group',
          _managementGroup,
          const {
            'state_government': 'State government',
            'govt_aided': 'Government aided',
            'private_unaided': 'Private unaided',
            'central_government': 'Central government',
            'others': 'Others',
          },
          (v) => update(() => _managementGroup = v),
          enabled: canEdit),
      _dropdown<int>('School category', _schoolCategory, _categories,
          (v) => update(() => _schoolCategory = v),
          enabled: canEdit),
      _dropdown<String>(
          'Board',
          _board,
          const {
            'CBSE': 'CBSE',
            'CISCE': 'CISCE (ICSE/ISC)',
            'State Board': 'State board',
            'Cambridge': 'Cambridge',
            'IB': 'IB',
            'Other': 'Other',
          },
          (v) => update(() => _board = v),
          enabled: canEdit),
      _field(_affiliation, 'Affiliation number', enabled: canEdit),
      _field(_medium, 'Medium of instruction', enabled: canEdit),
      _field(_yearEstablished, 'Year established',
          enabled: canEdit, keyboard: TextInputType.number),
      _section('Building and classrooms'),
      _dropdown<String>(
          'Status of building',
          _buildingStatus,
          const {
            'private_owned': 'Private owned',
            'rented': 'Rented',
            'government_owned': 'Government owned',
            'government_rent_free': 'Government, rent free',
            'no_building': 'No building',
            'other_department_building': 'Other department building',
          },
          (v) => update(() => _buildingStatus = v),
          enabled: canEdit),
      _field(_buildingBlocks, 'Building blocks in use',
          enabled: canEdit, keyboard: TextInputType.number),
      _field(_classroomsTotal, 'Classrooms for instruction',
          enabled: canEdit, keyboard: TextInputType.number),
      Row(children: [
        Expanded(
            child: _field(_classroomsGood, 'In good condition',
                enabled: canEdit, keyboard: TextInputType.number)),
        const SizedBox(width: 12),
        Expanded(
            child: _field(_classroomsMinor, 'Need minor repair',
                enabled: canEdit, keyboard: TextInputType.number)),
      ]),
      _field(_classroomsMajor, 'Need major repair',
          enabled: canEdit, keyboard: TextInputType.number),
      _note(
          'Good, minor and major repair must add up to the classroom total, or the export would not balance.',
          isDark),
      _dropdown<String>(
          'Boundary wall',
          _boundaryWall,
          const {
            'pucca': 'Pucca',
            'pucca_broken': 'Pucca but broken',
            'barbed_wire': 'Barbed wire',
            'hedges': 'Hedges',
            'none': 'No boundary wall',
            'partial': 'Partial',
            'under_construction': 'Under construction',
            'others': 'Others',
          },
          (v) => update(() => _boundaryWall = v),
          enabled: canEdit),
      _dropdown<String>(
          'Electricity',
          _electricity,
          const {
            'yes': 'Yes',
            'no': 'No',
            'not_functional': 'Yes, but not working',
          },
          (v) => update(() => _electricity = v),
          enabled: canEdit),
      _section('Toilets and water'),
      Row(children: [
        Expanded(
            child: _field(_toiletsBoys, 'Boys seats',
                enabled: canEdit, keyboard: TextInputType.number)),
        const SizedBox(width: 12),
        Expanded(
            child: _field(_toiletsBoysFunctional, 'Boys working',
                enabled: canEdit, keyboard: TextInputType.number)),
      ]),
      Row(children: [
        Expanded(
            child: _field(_toiletsGirls, 'Girls seats',
                enabled: canEdit, keyboard: TextInputType.number)),
        const SizedBox(width: 12),
        Expanded(
            child: _field(_toiletsGirlsFunctional, 'Girls working',
                enabled: canEdit, keyboard: TextInputType.number)),
      ]),
      _field(_toiletsCwsn, 'CWSN friendly seats',
          enabled: canEdit, keyboard: TextInputType.number),
      _dropdown<String>(
          'Drinking water',
          _drinkingWater,
          const {
            'yes': 'Yes',
            'no': 'No',
            'not_functional': 'Yes, but not working',
          },
          (v) => update(() => _drinkingWater = v),
          enabled: canEdit),
      _section('Facilities'),
      _flag('Library', _library, (v) => update(() => _library = v),
          enabled: canEdit),
      _flag('ICT lab', _ictLab, (v) => update(() => _ictLab = v),
          enabled: canEdit),
      _field(_computers, 'Computers for students',
          enabled: canEdit, keyboard: TextInputType.number),
      _flag('Internet', _internet, (v) => update(() => _internet = v),
          enabled: canEdit),
      _flag('Playground', _playground, (v) => update(() => _playground = v),
          enabled: canEdit),
      _flag('Ramp for wheelchair access', _ramp, (v) => update(() => _ramp = v),
          enabled: canEdit),
      _flag('Furniture for every student', _furniture,
          (v) => update(() => _furniture = v),
          enabled: canEdit),
      const SizedBox(height: 40),
    ];
  }

  Widget _exportTab(bool isDark) {
    final implemented = _coverage['implemented'] is List
        ? _coverage['implemented'] as List
        : const [];
    final missing = _coverage['not_implemented'] is List
        ? _coverage['not_implemented'] as List
        : const [];
    final enrolment =
        _rollup['enrolment'] is Map ? _rollup['enrolment'] as Map : const {};
    final classes =
        enrolment['classes'] is List ? enrolment['classes'] as List : const [];
    return EduFlowModuleListView(
      key: const ValueKey('compliance-export'),
      children: [
        EduFlowModuleCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Export the UDISE+ figures',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text(
                  '${_coverage['specification'] ?? 'UDISE+ Data Capture Format'}',
                  style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white60 : Colors.black54),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _downloading
                      ? null
                      : () => _download('/compliance/udise/export',
                          'udise-export-$_stamp.csv'),
                  icon: const EduFlowIcon(Icons.download_rounded, size: 18),
                  label: const Text('Download CSV'),
                ),
                const SizedBox(height: 8),
                Text(
                  '${_coverage['how_to_submit'] ?? ''}',
                  style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white60 : Colors.black54),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (classes.isNotEmpty)
          EduFlowModuleCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Enrolment counted from your records',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  LayoutBuilder(builder: (context, bounds) {
                    final wide = bounds.maxWidth >= 600 &&
                        MediaQuery.textScalerOf(context).scale(14) <= 18;
                    if (!wide) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: classes.map((raw) {
                          final entry = raw as Map<String, dynamic>;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              '${entry['class_name']} · ${entry['total']} students '
                              '(boys ${entry['male']}, girls ${entry['female']}, other ${entry['other']})',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          );
                        }).toList(),
                      );
                    }
                    Widget row(List<String> cells, {bool header = false}) =>
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(children: [
                            for (int i = 0; i < cells.length; i++)
                              Expanded(
                                flex: i == 0 ? 3 : 1,
                                child: Text(cells[i],
                                    textAlign: i == 0
                                        ? TextAlign.start
                                        : TextAlign.end,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                            fontWeight: header
                                                ? FontWeight.w700
                                                : FontWeight.w400)),
                              ),
                          ]),
                        );
                    return Column(children: [
                      row(['Class', 'Total', 'Boys', 'Girls', 'Other'],
                          header: true),
                      const Divider(height: 1),
                      EduFlowPagedSection(
                          totalItems: classes.length,
                          itemBuilder: (_, i) {
                            final entry = classes[i] as Map<String, dynamic>;
                            return Column(children: [
                              row([
                                '${entry['class_name'] ?? 'Not available'}',
                                '${entry['total'] ?? '—'}',
                                '${entry['male'] ?? '—'}',
                                '${entry['female'] ?? '—'}',
                                '${entry['other'] ?? '—'}'
                              ]),
                              const Divider(height: 1),
                            ]);
                          }),
                    ]);
                  }),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
        EduFlowModuleCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('What this fills in',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                ...implemented.map((raw) {
                  final entry = raw as Map<String, dynamic>;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '${entry['section']} · ${entry['questions']}: ${entry['note']}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  );
                }),
                const SizedBox(height: 10),
                const Text('What you still enter in the portal',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                ...missing.map((item) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child:
                          Text('· $item', style: const TextStyle(fontSize: 12)),
                    )),
              ],
            ),
          ),
        ),
        const SizedBox(height: 40),
      ],
    );
  }

  Widget _boardTab(bool isDark) {
    return EduFlowModuleListView(
      key: const ValueKey('compliance-board'),
      children: [
        EduFlowModuleCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Board return',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text(
                  'CBSE and state boards take their returns in their own portal or on their own forms, and no machine-readable format is published for them. This is EduFlow\'s own layout: the school details, the staff list and the enrolment by class that a return asks for, in three CSVs you can work from.',
                  style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white60 : Colors.black54),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _downloading
                          ? null
                          : () => _download(
                              '/compliance/board/return?part=school',
                              'board-return-school-$_stamp.csv'),
                      icon: const EduFlowIcon(Icons.download_rounded, size: 18),
                      label: const Text('School details'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _downloading
                          ? null
                          : () => _download(
                              '/compliance/board/return?part=staff',
                              'board-return-staff-$_stamp.csv'),
                      icon: const EduFlowIcon(Icons.download_rounded, size: 18),
                      label: const Text('Staff list'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _downloading
                          ? null
                          : () => _download(
                              '/compliance/board/return?part=enrolment',
                              'board-return-enrolment-$_stamp.csv'),
                      icon: const EduFlowIcon(Icons.download_rounded, size: 18),
                      label: const Text('Enrolment'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 40),
      ],
    );
  }
}
