import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../core/open_html_for_print.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_toast.dart';

/// ID cards: the print-ready sheet the backend already renders, reachable from the app.
///
/// The card itself is server-rendered HTML with the school's name, the student's
/// details and a printed code with the admission number under it. This screen is
/// the way to it: a class set for a whole class, or a single card for one student.
class IdCardsScreen extends StatefulWidget {
  const IdCardsScreen({super.key});

  @override
  State<IdCardsScreen> createState() => _IdCardsScreenState();
}

class _IdCardsScreenState extends State<IdCardsScreen> {
  bool _isLoading = true;
  bool _busy = false;
  List<Map<String, dynamic>> _classes = [];
  List<Map<String, dynamic>> _students = [];
  int? _classId;
  final _search = TextEditingController();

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
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        ApiService().get('/classes'),
        ApiService().get('/students'),
      ]);
      if (!mounted) return;
      setState(() {
        _classes = (results[0] is List ? results[0] as List : [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
        _students = (results[1] is List ? results[1] as List : [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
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

  Future<void> _open(String path, String filename) async {
    setState(() => _busy = true);
    try {
      final html = await ApiService().getText(path);
      final result = await openHtmlForPrint(filename, html);
      if (!mounted) return;
      _toast(result == filename
          ? 'Opened in a new tab. Use the browser print dialog to print or save as PDF.'
          : 'Saved $result');
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<Map<String, dynamic>> get _filteredStudents {
    final term = _search.text.trim().toLowerCase();
    final inClass = _classId == null
        ? _students
        : _students.where((s) => s['class_id'] == _classId).toList();
    if (term.isEmpty) return inClass;
    return inClass.where((s) {
      final name = s['full_name']?.toString().toLowerCase() ?? '';
      final roll = s['roll_number']?.toString().toLowerCase() ?? '';
      return name.contains(term) || roll.contains(term);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canPrint = auth.hasPermission('students.manage') ||
        auth.hasPermission('reports.view') ||
        auth.hasPermission('id_cards.print');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'ID cards',
      subtitle: 'A class set or one card, ready to print',
      icon: Icons.badge_rounded,
      onReload: _load,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(24),
              child: ListView(
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('A whole class',
                              style: TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 6),
                          Text(
                            'Every student in the class, laid out as a printable sheet. Each card carries the school name, the student, the class and roll, and the admission number under a printed code.',
                            style: TextStyle(
                                fontSize: 12,
                                color: isDark
                                    ? Colors.white60
                                    : Colors.black54),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              SizedBox(
                                width: 260,
                                child: DropdownButtonFormField<int>(
                                  initialValue: _classId,
                                  isExpanded: true,
                                  decoration:
                                      const InputDecoration(labelText: 'Class'),
                                  items: _classes.map((schoolClass) {
                                    final label = [
                                      schoolClass['name']?.toString() ?? 'Class',
                                      if (schoolClass['section'] != null)
                                        schoolClass['section'].toString(),
                                    ].join(' - ');
                                    return DropdownMenuItem<int>(
                                        value: schoolClass['id'] as int,
                                        child: Text(label,
                                            overflow: TextOverflow.ellipsis));
                                  }).toList(),
                                  onChanged: (v) => setState(() => _classId = v),
                                ),
                              ),
                              FilledButton.icon(
                                onPressed: !canPrint || _busy || _classId == null
                                    ? null
                                    : () => _open(
                                        '/students/id-cards?class_id=$_classId',
                                        'id-cards-class-$_classId.html'),
                                icon: const Icon(Icons.print_rounded, size: 18),
                                label: const Text('Open the class set'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('One student',
                              style: TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _search,
                            decoration: const InputDecoration(
                              labelText: 'Find a student',
                              prefixIcon: Icon(Icons.search),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: 10),
                          if (_filteredStudents.isEmpty)
                            Text('No students match.',
                                style: TextStyle(
                                    fontSize: 12,
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.black54))
                          else
                            ..._filteredStudents.take(50).map((student) {
                              return ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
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
                                trailing: TextButton(
                                  onPressed: !canPrint || _busy
                                      ? null
                                      : () => _open(
                                          '/students/${student['id']}/id-card',
                                          'id-card-${student['id']}.html'),
                                  child: const Text('Card'),
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
                  ),
                  if (_busy) ...[
                    const SizedBox(height: 12),
                    const LinearProgressIndicator(),
                  ],
                  const SizedBox(height: 40),
                ],
              ),
            ),
    );
  }
}
