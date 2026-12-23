import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_scroll_fab.dart';
import 'package:flutter/material.dart';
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
      final values = await showDialog<Map<String, dynamic>>(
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
    final values = await showDialog<Map<String, dynamic>>(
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

  Future<void> _delete(String path, String what) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text('Delete this $what?'),
        content: Text('This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService().delete(path);
      _toast('$what deleted');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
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
      title: 'Awards and matches',
      subtitle: 'Recognitions, sports and student achievements',
      icon: Icons.emoji_events_outlined,
      onReload: _load,
      floatingActionButton: canManage
          ? EduFlowAdaptiveFab(
              onPressed: _tab == 'Awards' ? _addAward : _addMatch,
              icon: const Icon(Icons.add),
              label: Text(_tab == 'Awards' ? 'Add award' : 'Add match'),
            )
          : null,
      body: Padding(
        padding: const EdgeInsets.all(12),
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
                  ? const Center(child: CircularProgressIndicator())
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
    if (_awards.isEmpty) {
      return Center(
        child: Text(
          'No awards recorded yet. An award is what the school puts on the board: the child, what they won, and how far it went.',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 13, color: isDark ? Colors.white60 : Colors.black54),
        ),
      );
    }
    return ListView.separated(
      itemCount: _awards.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final award = _awards[i] as Map<String, dynamic>;
        final on = award['awarded_on']?.toString().split('T').first;
        return EduFlowModuleCard(
          child: ListTile(
            leading: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.emoji_events_rounded,
                  color: Colors.amber, size: 20),
            ),
            title: Text(award['title']?.toString() ?? 'Award',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(
              [
                award['student_name']?.toString() ?? 'Student',
                if (award['class_name'] != null) award['class_name'].toString(),
                _pretty(award['category']?.toString() ?? ''),
                _pretty(award['level']?.toString() ?? ''),
                if (on != null) on,
              ].join(' · '),
            ),
            trailing: canManage
                ? IconButton(
                    tooltip: 'Delete award',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () =>
                        _delete('/achievements/awards/${award['id']}', 'award'),
                  )
                : null,
          ),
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
    final picked = await showDialog<List<int>>(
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
      await ApiService().put(
          '/achievements/matches/${match['id']}/squad', {'student_ids': picked});
      _toast('Squad saved');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Widget _matchesList(bool canManage, bool isDark) {
    if (_matches.isEmpty) {
      return Center(
        child: Text(
          'No matches recorded yet. A match is the sport, the team, the opponent, the score and how it went.',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 13, color: isDark ? Colors.white60 : Colors.black54),
        ),
      );
    }
    return ListView.separated(
      itemCount: _matches.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final match = _matches[i] as Map<String, dynamic>;
        final played = match['played_on']?.toString().split('T').first;
        final result = match['result']?.toString() ?? '';
        final colour = result == 'won'
            ? Colors.green
            : result == 'lost'
                ? Colors.red
                : Colors.grey;
        return EduFlowModuleCard(
          child: ListTile(
            leading: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: colour.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.sports_soccer_rounded, color: colour, size: 20),
            ),
            title: Text(
                '${match['sport'] ?? 'Match'} vs ${match['opponent'] ?? ''}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(
              [
                if (match['team'] != null) match['team'].toString(),
                if (played != null) played,
                if (match['venue'] != null) match['venue'].toString(),
                if (match['score_for'] != null ||
                    match['score_against'] != null)
                  '${match['score_for'] ?? '-'} - ${match['score_against'] ?? '-'}',
                _squadLine(match),
              ].where((s) => s.isNotEmpty).join(' · '),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: colour.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(_pretty(result),
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: colour)),
                ),
                if (canManage)
                  IconButton(
                    tooltip: 'Squad',
                    icon: const Icon(Icons.groups_rounded),
                    onPressed: () => _editSquad(match),
                  ),
                if (canManage)
                  IconButton(
                    tooltip: 'Delete match',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _delete(
                        '/achievements/matches/${match['id']}', 'match'),
                  ),
              ],
            ),
          ),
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
    return AlertDialog(
      scrollable: true,
      title: const Text('Add an award'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _key,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Autocomplete<Map<String, dynamic>>(
                  displayStringForOption: _label,
                  optionsBuilder: (value) {
                    final query = value.text.trim().toLowerCase();
                    final all = widget.students
                        .map((s) => s as Map<String, dynamic>)
                        .toList();
                    if (query.isEmpty) return all.take(20);
                    return all
                        .where((s) => _label(s).toLowerCase().contains(query))
                        .take(20);
                  },
                  onSelected: (s) => setState(() => _student = s),
                  fieldViewBuilder: (context, controller, focusNode, onSubmit) {
                    return TextFormField(
                      controller: controller,
                      focusNode: focusNode,
                      decoration: const InputDecoration(
                          labelText: 'Student',
                          hintText: 'Search by name or class'),
                      validator: (_) =>
                          _student == null ? 'Pick the student' : null,
                    );
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(
                      labelText: 'What they won',
                      hintText: 'e.g. First place, district science fair'),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Say what the award is'
                      : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _category,
                        isExpanded: true,
                        decoration:
                            const InputDecoration(labelText: 'Category'),
                        items: widget.categories
                            .map((c) => DropdownMenuItem(
                                value: c,
                                child:
                                    Text(c[0].toUpperCase() + c.substring(1))))
                            .toList(),
                        onChanged: (v) =>
                            setState(() => _category = v ?? 'other'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _level,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Level'),
                        items: widget.levels
                            .map((l) => DropdownMenuItem(
                                value: l, child: Text(l.replaceAll('_', ' '))))
                            .toList(),
                        onChanged: (v) =>
                            setState(() => _level = v ?? 'school'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _awardedOn ?? DateTime.now(),
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) setState(() => _awardedOn = picked);
                  },
                  icon: const Icon(Icons.event_rounded, size: 16),
                  label: Text(_awardedOn == null
                      ? 'Date (today)'
                      : '${_awardedOn!.year}-${_awardedOn!.month.toString().padLeft(2, '0')}-${_awardedOn!.day.toString().padLeft(2, '0')}'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _description,
                  maxLines: 2,
                  decoration:
                      const InputDecoration(labelText: 'Note (optional)'),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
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
          child: const Text('Add award'),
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
  String _result = 'won';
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
    return AlertDialog(
      scrollable: true,
      title: const Text('Add a match'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _key,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _sport,
                  decoration: const InputDecoration(
                      labelText: 'Sport', hintText: 'e.g. Cricket'),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Say which sport'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _opponent,
                  decoration: const InputDecoration(
                      labelText: 'Opponent', hintText: 'e.g. St Marys School'),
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
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Our score'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _scoreAgainst,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Their score'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _result,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Result'),
                        items: widget.results
                            .map((r) => DropdownMenuItem(
                                value: r,
                                child:
                                    Text(r[0].toUpperCase() + r.substring(1))))
                            .toList(),
                        onChanged: (v) => setState(() => _result = v ?? 'won'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _playedOn ?? DateTime.now(),
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null)
                            setState(() => _playedOn = picked);
                        },
                        icon: const Icon(Icons.event_rounded, size: 16),
                        label: Text(_playedOn == null
                            ? 'Played on'
                            : '${_playedOn!.year}-${_playedOn!.month.toString().padLeft(2, '0')}-${_playedOn!.day.toString().padLeft(2, '0')}'),
                      ),
                    ),
                  ],
                ),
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
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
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
              if (_venue.text.trim().isNotEmpty) 'venue': _venue.text.trim(),
              if (num_(_scoreFor) != null) 'score_for': num_(_scoreFor),
              if (num_(_scoreAgainst) != null)
                'score_against': num_(_scoreAgainst),
              if (_playedOn != null)
                'played_on':
                    '${_playedOn!.year}-${_playedOn!.month.toString().padLeft(2, '0')}-${_playedOn!.day.toString().padLeft(2, '0')}',
            });
          },
          child: const Text('Add match'),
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
        _students =
            (res is List ? res : []).map((e) => e as Map<String, dynamic>).toList();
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
    return AlertDialog(
      title: Text('Squad for ${widget.matchLabel}'),
      content: SizedBox(
        width: 460,
        height: 460,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _search,
              decoration: const InputDecoration(
                labelText: 'Search students',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Text('${_chosen.length} picked',
                style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 4),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _filtered.isEmpty
                      ? const Center(
                          child: Text('No students match that search.',
                              style: TextStyle(fontSize: 13)))
                      : ListView.builder(
                          itemCount: _filtered.length,
                          itemBuilder: (context, i) {
                            final student = _filtered[i];
                            final id = student['id'] as int;
                            return CheckboxListTile(
                              dense: true,
                              value: _chosen.contains(id),
                              title: Text(student['full_name']?.toString() ?? '',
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
