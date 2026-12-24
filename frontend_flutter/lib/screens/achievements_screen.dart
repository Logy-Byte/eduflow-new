import '../core/responsive_layout.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/service_directory_controls.dart';
import '../widgets/module_directory_row.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/eduflow_date_picker.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_scroll_fab.dart';
import '../widgets/eduflow_edit_guard.dart';
import 'package:flutter/material.dart';
import '../widgets/student_form_controls.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';

/// Awards and matches: what the school can show on a board, and who won what.
class AchievementsScreen extends StatefulWidget {
  const AchievementsScreen({super.key});

  @override
  State<AchievementsScreen> createState() => _AchievementsScreenState();
}

class _AchievementsScreenState extends State<AchievementsScreen> {
  static const _tabs = ['Awards', 'Matches'];
  static const _categories = [
    'academic',
    'sports',
    'cultural',
    'service',
    'other',
  ];
  static const _levels = [
    'school',
    'inter_school',
    'district',
    'state',
    'national',
    'international',
  ];
  static const _results = ['won', 'lost', 'drawn', 'cancelled'];

  String _tab = 'Awards';
  String _query = '';
  bool _isLoading = true;
  List<dynamic> _awards = [];
  List<dynamic> _matches = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        ApiService().get('/achievements/awards'),
        ApiService().get('/achievements/matches'),
      ]);
      if (!mounted) return;
      setState(() {
        _awards = results[0] is List ? results[0] as List : [];
        _matches = results[1] is List ? results[1] as List : [];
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

  Future<List<dynamic>> _students() async {
    final res = await ApiService().get('/students');
    return res is List ? res : [];
  }

  Future<void> _addAward() async {
    try {
      final students = await _students();
      if (!mounted) return;
      if (students.isEmpty) {
        _toast('Add a student first.');
        return;
      }
      final values = await showEduFlowForm<Map<String, dynamic>>(
        context: context,
        builder: (ctx) => _AwardDialog(
          students: students,
          categories: _categories,
          levels: _levels,
        ),
      );
      if (values == null) return;
      await ApiService().post('/achievements/awards', values);
      _toast('Award added');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _addMatch() async {
    final values = await showEduFlowForm<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _MatchDialog(results: _results),
    );
    if (values == null) return;
    try {
      await ApiService().post('/achievements/matches', values);
      _toast('Match added');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<bool> _delete(String path, String what, String name) async {
    final auth = context.read<AuthProvider>();
    if (!(auth.hasPermission('students.manage') ||
        auth.hasPermission('events.manage'))) return false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text('Delete this $what?'),
        content: Text('Delete $name? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Row(mainAxisSize: MainAxisSize.min, children: [
              EduFlowIcon(Icons.delete_outline, size: 18),
              SizedBox(width: 8),
              Text('Delete')
            ]),
          ),
        ],
      ),
    );
    if (ok != true ||
        !mounted ||
        !(auth.hasPermission('students.manage') ||
            auth.hasPermission('events.manage'))) return false;
    try {
      await ApiService().delete(path);
      _toast('$what deleted');
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  static String _pretty(String value) {
    final spaced = value.replaceAll('_', ' ');
    return spaced.isEmpty
        ? spaced
        : spaced[0].toUpperCase() + spaced.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('students.manage') ||
        auth.hasPermission('events.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      maxContentWidth: EduFlowResponsive.directoryMaxWidth,
      title: 'Awards and matches',
      subtitle: 'Recognitions, sports and student achievements',
      icon: Icons.emoji_events_outlined,
      onReload: _load,
      refreshEnabled: !_isLoading,
      floatingActionButton: canManage
          ? EduFlowAdaptiveFab(
              onPressed: _tab == 'Awards' ? _addAward : _addMatch,
              icon: const EduFlowIcon(Icons.add),
              label: Text(_tab == 'Awards' ? 'Add award' : 'Add match'),
            )
          : null,
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ServiceDirectorySearch(
                hint: 'Search achievements…',
                onChanged: (v) => setState(() => _query = v)),
            const SizedBox(height: 10),
            EduFlowFilterTabs<String>(
              items: _tabs,
              selectedItem: _tab,
              labelBuilder: (t) => t,
              onSelected: (t) => setState(() => _tab = t),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: _isLoading
                  ? const Center(child: EduFlowLoadingIndicator())
                  : _tab == 'Awards'
                      ? _awardsList(canManage, isDark)
                      : _matchesList(canManage, isDark),
            ),
          ],
        ),
      ),
    );
  }

  Widget _awardsList(bool canManage, bool isDark) {
    final rows = filterServiceDirectory(_awards, _query,
        ['title', 'student_name', 'class_name', 'category', 'level']);
    if (rows.isEmpty) {
      return ServiceDirectoryEmpty(
          icon: Icons.emoji_events_outlined,
          title: _query.trim().isEmpty
              ? 'No awards recorded yet'
              : 'No matches found',
          message: _query.trim().isEmpty
              ? 'Recognitions and awards appear here.'
              : 'Try another search.');
    }
    return EduFlowModuleListView.separated(
      adaptiveDirectory: true,
      itemCount: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final award = rows[i] as Map<String, dynamic>;
        final on = award['awarded_on']?.toString().split('T').first;
        final title = award['title']?.toString() ?? 'Award';
        final pupil = award['student_name']?.toString() ?? 'Student';
        final recordActions = <ModuleDirectoryAction>[
          if (canManage)
            ModuleDirectoryAction(
                Icons.delete_outline,
                'Delete award',
                () => _delete(
                    '/achievements/awards/${award['id']}', 'award', title),
                runFromDetail: () => _delete(
                    '/achievements/awards/${award['id']}', 'award', title),
                destructive: true)
        ];
        void open([Object? identity]) => showReadOnlyRecord(context,
            titleHeroTag: identity,
            heading: 'Award details',
            title: title,
            icon: Icons.emoji_events_outlined,
            fields: {
              'Student': pupil,
              'Class': award['class_name'],
              'Category': _pretty(award['category']?.toString() ?? ''),
              'Level': _pretty(award['level']?.toString() ?? ''),
              'Date': on,
              'Description': award['description'] ?? award['note'],
            },
            actions: recordActions);
        return ModuleDirectoryRow(
          title: title,
          icon: Icons.emoji_events_outlined,
          caption: pupil,
          menuTooltip: 'Award actions',
          onOpenWithIdentity: open,
          actions: recordActions,
        );
      },
    );
  }

  /// "3 in squad: Asha, Ravi, Meera" or "No squad picked yet".
  static String _squadLine(Map<String, dynamic> match) {
    final squad = match['squad'] is List ? match['squad'] as List : const [];
    if (squad.isEmpty) return 'No squad picked yet';
    final students = match['squad_students'] is List
        ? match['squad_students'] as List
        : const [];
    final names = students
        .map((s) => (s as Map<String, dynamic>)['full_name']?.toString() ?? '')
        .where((n) => n.isNotEmpty)
        .toList();
    if (names.isEmpty) return '${squad.length} in squad';
    final shown = names.take(3).join(', ');
    final more = names.length > 3 ? ' +${names.length - 3}' : '';
    return '${names.length} in squad: $shown$more';
  }

  Future<void> _editSquad(Map<String, dynamic> match) async {
    final picked = await showEduFlowForm<List<int>>(
      context: context,
      builder: (ctx) => _SquadDialog(
        matchLabel:
            '${match['sport'] ?? 'Match'} vs ${match['opponent'] ?? ''}',
        selected: (match['squad'] is List ? match['squad'] as List : const [])
            .map((v) => int.tryParse(v.toString()) ?? 0)
            .where((v) => v != 0)
            .toList(),
      ),
    );
    if (picked == null) return;
    try {
      await ApiService().put('/achievements/matches/${match['id']}/squad',
          {'student_ids': picked});
      _toast('Squad saved');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Widget _matchesList(bool canManage, bool isDark) {
    final rows = filterServiceDirectory(
        _matches, _query, ['sport', 'team', 'opponent', 'venue', 'result']);
    if (rows.isEmpty) {
      return ServiceDirectoryEmpty(
          icon: Icons.sports_soccer_rounded,
          title: _query.trim().isEmpty
              ? 'No matches recorded yet'
              : 'No matches found',
          message: _query.trim().isEmpty
              ? 'Sports results and squads appear here.'
              : 'Try another search.');
    }
    return EduFlowModuleListView.separated(
      adaptiveDirectory: true,
      itemCount: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final match = rows[i] as Map<String, dynamic>;
        final played = match['played_on']?.toString().split('T').first;
        final result = match['result']?.toString() ?? '';
        final title =
            '${match['sport'] ?? 'Match'} vs ${match['opponent'] ?? ''}';
        final recordActions = <ModuleDirectoryAction>[
          if (canManage) ...[
            ModuleDirectoryAction(
                Icons.groups_rounded, 'Squad', () => _editSquad(match)),
            ModuleDirectoryAction(
                Icons.delete_outline,
                'Delete match',
                () => _delete(
                    '/achievements/matches/${match['id']}', 'match', title),
                runFromDetail: () => _delete(
                    '/achievements/matches/${match['id']}', 'match', title),
                destructive: true),
          ]
        ];
        void open([Object? identity]) => showReadOnlyRecord(context,
            titleHeroTag: identity,
            heading: 'Match details',
            title: title,
            icon: Icons.sports_soccer_rounded,
            fields: {
              'Team': match['team'],
              'Date': played,
              'Location': match['venue'],
              'Score': match['score_for'] != null ||
                      match['score_against'] != null
                  ? '${match['score_for'] ?? '-'} - ${match['score_against'] ?? '-'}'
                  : null,
              'Status': _pretty(result),
              'Squad': _squadLine(match),
            },
            actions: recordActions);
        return ModuleDirectoryRow(
          title: title,
          icon: Icons.sports_soccer_rounded,
          caption: [_pretty(result), if (played != null) played].join(' · '),
          captionColor: result == 'won'
              ? (isDark ? Colors.green.shade300 : Colors.green.shade800)
              : result == 'lost'
                  ? (isDark ? Colors.red.shade300 : Colors.red.shade800)
                  : null,
          menuTooltip: 'Match actions',
          onOpenWithIdentity: open,
          actions: recordActions,
        );
      },
    );
  }
}

class _AwardDialog extends StatefulWidget {
  final List<dynamic> students;
  final List<String> categories;
  final List<String> levels;

  const _AwardDialog({
    required this.students,
    required this.categories,
    required this.levels,
  });

  @override
  State<_AwardDialog> createState() => _AwardDialogState();
}

class _AwardDialogState extends State<_AwardDialog> {
  final _key = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  Map<String, dynamic>? _student;
  String _category = 'academic';
  String _level = 'school';
  DateTime? _awardedOn;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  String _label(Map<String, dynamic> s) {
    final cls = s['class_name']?.toString();
    final name = s['full_name']?.toString() ?? 'Student';
    return cls == null || cls.isEmpty ? name : '$name · $cls';
  }

  @override
  Widget build(BuildContext context) {
    return EduFlowFormSheet(
      title: 'Add an award',
      icon: Icons.emoji_events_rounded,
      body: SizedBox(
        width: double.infinity,
        child: Form(
          key: _key,
          onChanged: () => setState(() {}),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              EduFlowSearchSelect<Map<String, dynamic>>(
                autovalidateMode: AutovalidateMode.onUserInteraction,
                value: _student,
                decoration: const InputDecoration(
                  label: StudentFormLabel('Student', required: true),
                  prefixIcon:
                      EduFlowIcon(Icons.person_search_rounded, size: 22),
                ),
                items: [
                  for (final raw in widget.students)
                    DropdownMenuItem<Map<String, dynamic>>(
                      value: raw as Map<String, dynamic>,
                      child: Text(_label(raw)),
                    ),
                ],
                onChanged: (s) => setState(() => _student = s),
                validator: (v) => v == null ? 'Pick the student' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                autovalidateMode: AutovalidateMode.onUserInteraction,
                controller: _title,
                decoration: const InputDecoration(
                    label: StudentFormLabel('What they won', required: true),
                    prefixIcon:
                        EduFlowIcon(Icons.emoji_events_outlined, size: 22),
                    hintText: 'e.g. First place, district science fair'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Say what the award is'
                    : null,
              ),
              const SizedBox(height: 12),
              LayoutBuilder(builder: (context, bounds) {
                final width = bounds.maxWidth < 360
                    ? bounds.maxWidth
                    : (bounds.maxWidth - 8) / 2;
                return Wrap(spacing: 8, runSpacing: 12, children: [
                  SizedBox(
                    width: width,
                    child: EduFlowSearchSelect<String>(
                      value: _category,
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Category',
                          prefixIcon:
                              EduFlowIcon(Icons.category_outlined, size: 22)),
                      items: widget.categories
                          .map((c) => DropdownMenuItem(
                              value: c,
                              child: Text(c[0].toUpperCase() + c.substring(1))))
                          .toList(),
                      onChanged: (v) =>
                          setState(() => _category = v ?? 'other'),
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: EduFlowSearchSelect<String>(
                      value: _level,
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Level',
                          prefixIcon: EduFlowIcon(Icons.emoji_events_outlined,
                              size: 22)),
                      items: widget.levels
                          .map((l) => DropdownMenuItem(
                              value: l, child: Text(l.replaceAll('_', ' '))))
                          .toList(),
                      onChanged: (v) => setState(() => _level = v ?? 'school'),
                    ),
                  ),
                ]);
              }),
              const SizedBox(height: 12),
              ServiceDateField(
                label: 'Award date',
                onTap: () async {
                  final picked = await showEduFlowDatePicker(
                    context: context,
                    initialDate: _awardedOn ?? DateTime.now(),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) setState(() => _awardedOn = picked);
                },
                value: _awardedOn == null
                    ? 'Date (today)'
                    : '${_awardedOn!.year}-${_awardedOn!.month.toString().padLeft(2, '0')}-${_awardedOn!.day.toString().padLeft(2, '0')}',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _description,
                maxLines: 2,
                decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                    prefixIcon: EduFlowIcon(Icons.notes_rounded, size: 22)),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          icon: const EduFlowIcon(Icons.add_rounded),
          onPressed: _title.text.trim().isEmpty || _student == null
              ? null
              : () {
                  if (!_key.currentState!.validate()) return;
                  Navigator.pop(context, {
                    'student_id': _student!['id'],
                    'title': _title.text.trim(),
                    'category': _category,
                    'level': _level,
                    if (_awardedOn != null)
                      'awarded_on':
                          '${_awardedOn!.year}-${_awardedOn!.month.toString().padLeft(2, '0')}-${_awardedOn!.day.toString().padLeft(2, '0')}',
                    if (_description.text.trim().isNotEmpty)
                      'description': _description.text.trim(),
                  });
                },
          label: const Text('Add award'),
        ),
      ],
    );
  }
}

class _MatchDialog extends StatefulWidget {
  final List<String> results;
  const _MatchDialog({required this.results});

  @override
  State<_MatchDialog> createState() => _MatchDialogState();
}

class _MatchDialogState extends State<_MatchDialog> {
  final _key = GlobalKey<FormState>();
  final _sport = TextEditingController();
  final _team = TextEditingController();
  final _opponent = TextEditingController();
  final _venue = TextEditingController();
  final _scoreFor = TextEditingController();
  final _scoreAgainst = TextEditingController();
  String? _result;
  static String? _scoreError(String? input) {
    final v = (input ?? '').trim();
    if (v.isEmpty) return null;
    final value = int.tryParse(v);
    return value == null || value < 0 ? 'Enter a nonnegative score' : null;
  }

  DateTime? _playedOn;

  @override
  void dispose() {
    for (final c in [
      _sport,
      _team,
      _opponent,
      _venue,
      _scoreFor,
      _scoreAgainst
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return EduFlowFormSheet(
      title: 'Add a match',
      icon: Icons.sports_soccer_rounded,
      body: SizedBox(
        width: double.infinity,
        child: Form(
          key: _key,
          onChanged: () => setState(() {}),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                autovalidateMode: AutovalidateMode.onUserInteraction,
                controller: _sport,
                decoration: const InputDecoration(
                    label: StudentFormLabel('Sport', required: true),
                    hintText: 'e.g. Cricket'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Say which sport' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                autovalidateMode: AutovalidateMode.onUserInteraction,
                controller: _opponent,
                decoration: const InputDecoration(
                    label: StudentFormLabel('Opponent', required: true),
                    hintText: 'e.g. St Marys School'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Say who the match was against'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _team,
                decoration: const InputDecoration(
                    labelText: 'Our team (optional)',
                    hintText: 'e.g. Under-16 A'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _scoreFor,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      validator: _scoreError,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Our score'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _scoreAgainst,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      validator: _scoreError,
                      keyboardType: TextInputType.number,
                      decoration:
                          const InputDecoration(labelText: 'Their score'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LayoutBuilder(builder: (context, bounds) {
                final width = bounds.maxWidth < 360
                    ? bounds.maxWidth
                    : (bounds.maxWidth - 8) / 2;
                return Wrap(spacing: 8, runSpacing: 12, children: [
                  SizedBox(
                    width: width,
                    child: EduFlowSearchSelect<String>(
                      value: _result,
                      isExpanded: true,
                      decoration: const InputDecoration(
                          label: StudentFormLabel('Result', required: true),
                          prefixIcon:
                              EduFlowIcon(Icons.fact_check_outlined, size: 22)),
                      items: widget.results
                          .map((r) => DropdownMenuItem(
                              value: r,
                              child: Text(r[0].toUpperCase() + r.substring(1))))
                          .toList(),
                      onChanged: (v) => setState(() => _result = v),
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: ServiceDateField(
                      label: 'Match date',
                      onTap: () async {
                        final picked = await showEduFlowDatePicker(
                          context: context,
                          initialDate: _playedOn ?? DateTime.now(),
                          firstDate: DateTime(2000),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) setState(() => _playedOn = picked);
                      },
                      value: _playedOn == null
                          ? 'Played on'
                          : '${_playedOn!.year}-${_playedOn!.month.toString().padLeft(2, '0')}-${_playedOn!.day.toString().padLeft(2, '0')}',
                    ),
                  ),
                ]);
              }),
              const SizedBox(height: 12),
              TextFormField(
                controller: _venue,
                decoration: const InputDecoration(
                    labelText: 'Venue (optional)',
                    hintText: 'e.g. Home ground'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          icon: const EduFlowIcon(Icons.add_rounded),
          onPressed: _sport.text.trim().isEmpty ||
                  _opponent.text.trim().isEmpty ||
                  _result == null ||
                  _scoreError(_scoreFor.text) != null ||
                  _scoreError(_scoreAgainst.text) != null
              ? null
              : () {
                  if (!_key.currentState!.validate()) return;
                  int? num_(TextEditingController c) {
                    final text = c.text.trim();
                    return text.isEmpty ? null : int.tryParse(text);
                  }

                  Navigator.pop(context, {
                    'sport': _sport.text.trim(),
                    'opponent': _opponent.text.trim(),
                    'result': _result,
                    if (_team.text.trim().isNotEmpty) 'team': _team.text.trim(),
                    if (_venue.text.trim().isNotEmpty)
                      'venue': _venue.text.trim(),
                    if (num_(_scoreFor) != null) 'score_for': num_(_scoreFor),
                    if (num_(_scoreAgainst) != null)
                      'score_against': num_(_scoreAgainst),
                    if (_playedOn != null)
                      'played_on':
                          '${_playedOn!.year}-${_playedOn!.month.toString().padLeft(2, '0')}-${_playedOn!.day.toString().padLeft(2, '0')}',
                  });
                },
          label: const Text('Add match'),
        ),
      ],
    );
  }
}

class _SquadDialog extends StatefulWidget {
  const _SquadDialog({required this.matchLabel, required this.selected});

  final String matchLabel;
  final List<int> selected;

  @override
  State<_SquadDialog> createState() => _SquadDialogState();
}

class _SquadDialogState extends State<_SquadDialog> {
  final _search = TextEditingController();
  late Set<int> _chosen = widget.selected.toSet();
  bool _isLoading = true;
  List<Map<String, dynamic>> _students = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await ApiService().get('/students');
      if (!mounted) return;
      setState(() {
        _students = (res is List ? res : [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      EduFlowToast.show(context, friendlyError(e));
    }
  }

  List<Map<String, dynamic>> get _filtered {
    final term = _search.text.trim().toLowerCase();
    if (term.isEmpty) return _students;
    return _students.where((s) {
      final name = s['full_name']?.toString().toLowerCase() ?? '';
      final roll = s['roll_number']?.toString().toLowerCase() ?? '';
      final cls = s['class_name']?.toString().toLowerCase() ?? '';
      return name.contains(term) || roll.contains(term) || cls.contains(term);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return EduFlowFormSheet(
      title: 'Squad for ${widget.matchLabel}',
      icon: Icons.groups_rounded,
      body: SizedBox(
        width: double.infinity,
        height: 460,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ServiceDirectorySearch(
              controller: _search,
              hint: 'Search students…',
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Text('${_chosen.length} picked',
                style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 4),
            Expanded(
              child: _isLoading
                  ? const Center(child: EduFlowLoadingIndicator())
                  : _filtered.isEmpty
                      ? const Center(
                          child: Text('No students match that search.',
                              style: TextStyle(fontSize: 13)))
                      : EduFlowModuleListView.builder(
                          itemCount: _filtered.length,
                          itemBuilder: (context, i) {
                            final student = _filtered[i];
                            final id = student['id'] as int;
                            return CheckboxListTile(
                              dense: true,
                              value: _chosen.contains(id),
                              title: Text(
                                  student['full_name']?.toString() ?? '',
                                  style: const TextStyle(fontSize: 13)),
                              subtitle: Text(
                                [
                                  if (student['class_name'] != null)
                                    student['class_name'].toString(),
                                  if (student['roll_number'] != null)
                                    'roll ${student['roll_number']}',
                                ].join(' · '),
                                style: const TextStyle(fontSize: 11),
                              ),
                              onChanged: (v) => setState(() {
                                if (v == true) {
                                  _chosen.add(id);
                                } else {
                                  _chosen.remove(id);
                                }
                              }),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _chosen.toList()),
          child: const Text('Save squad'),
        ),
      ],
    );
  }
}
