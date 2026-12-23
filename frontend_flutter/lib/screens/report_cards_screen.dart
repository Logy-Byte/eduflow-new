import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../core/save_bytes_file.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_toast.dart';

/// Report cards: one printable PDF per student per term, from the marks already held.
class ReportCardsScreen extends StatefulWidget {
  const ReportCardsScreen({super.key});

  @override
  State<ReportCardsScreen> createState() => _ReportCardsScreenState();
}

class _ReportCardsScreenState extends State<ReportCardsScreen> {
  bool _isLoading = true;
  bool _busy = false;
  List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _terms = [];
  Map<String, dynamic>? _card;
  int? _studentId;
  int? _examId;

  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadStudents();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadStudents() async {
    setState(() => _isLoading = true);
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
      _toast(friendlyError(e));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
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

  Future<void> _pickStudent(Map<String, dynamic> student) async {
    setState(() {
      _studentId = student['id'] as int;
      _card = null;
      _terms = [];
      _examId = null;
    });
    try {
      final res =
          await ApiService().get('/report-cards/students/${student['id']}');
      if (!mounted) return;
      final terms = res is Map && res['terms'] is List
          ? (res['terms'] as List).map((e) => e as Map<String, dynamic>).toList()
          : <Map<String, dynamic>>[];
      setState(() => _terms = terms);
      if (terms.isNotEmpty) {
        await _pickTerm(terms.first['exam_id'] as int);
      }
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _pickTerm(int examId) async {
    if (_studentId == null) return;
    setState(() {
      _examId = examId;
      _card = null;
    });
    try {
      final res = await ApiService().get(
          '/report-cards/students/$_studentId/data?exam_id=$examId');
      if (!mounted) return;
      setState(() => _card =
          res is Map<String, dynamic> ? res : null);
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _download() async {
    if (_studentId == null || _examId == null) return;
    setState(() => _busy = true);
    try {
      final bytes = await ApiService().getBytes(
          '/report-cards/students/$_studentId/pdf?exam_id=$_examId');
      final name = (_card?['student']?['name'] ?? 'student')
          .toString()
          .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')
          .toLowerCase();
      final saved = await saveBytesFile('report-card-$name.pdf', bytes, 'application/pdf');
      if (!mounted) return;
      _toast('Saved $saved');
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canPrint = auth.hasPermission('reports.view') ||
        auth.hasPermission('exams.manage') ||
        auth.hasPermission('students.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'Report cards',
      subtitle: 'One printable card per student per term',
      icon: Icons.assignment_rounded,
      onReload: _loadStudents,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 300,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextField(
                          controller: _search,
                          decoration: const InputDecoration(
                            labelText: 'Find a student',
                            prefixIcon: Icon(Icons.search),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 10),
                        Expanded(
                          child: _filtered.isEmpty
                              ? Text('No students match that search.',
                                  style: TextStyle(
                                      fontSize: 13,
                                      color: isDark
                                          ? Colors.white60
                                          : Colors.black54))
                              : ListView.builder(
                                  itemCount: _filtered.length,
                                  itemBuilder: (context, i) {
                                    final student = _filtered[i];
                                    final selected = student['id'] == _studentId;
                                    return ListTile(
                                      dense: true,
                                      selected: selected,
                                      title: Text(
                                          student['full_name']?.toString() ?? '',
                                          style:
                                              const TextStyle(fontSize: 13)),
                                      subtitle: Text(
                                        [
                                          if (student['class_name'] != null)
                                            student['class_name'].toString(),
                                          if (student['roll_number'] != null)
                                            'roll ${student['roll_number']}',
                                        ].join(' · '),
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                      onTap: () => _pickStudent(student),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(child: _detail(isDark, canPrint)),
                ],
              ),
            ),
    );
  }

  Widget _detail(bool isDark, bool canPrint) {
    if (_studentId == null) {
      return Center(
        child: Text(
          'Pick a student to see their report cards. A card is built from the marks already recorded for a published exam.',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 13, color: isDark ? Colors.white60 : Colors.black54),
        ),
      );
    }
    if (_terms.isEmpty) {
      return Center(
        child: Text(
          'This student has no published marks yet, so there is no report card to print.',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 13, color: isDark ? Colors.white60 : Colors.black54),
        ),
      );
    }
    return ListView(
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _terms.map((term) {
            final selected = term['exam_id'] == _examId;
            return ChoiceChip(
              label: Text(term['name']?.toString() ?? 'Exam',
                  style: const TextStyle(fontSize: 12)),
              selected: selected,
              onSelected: (_) => _pickTerm(term['exam_id'] as int),
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        if (_card == null)
          const Padding(
            padding: EdgeInsets.only(top: 30),
            child: Center(child: CircularProgressIndicator()),
          )
        else
          EduFlowModuleCard(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_card!['school']?['name']?.toString() ?? '',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(
                    '${_card!['student']?['name'] ?? ''}'
                    '${_card!['student']?['class_name'] != null ? ' · ${_card!['student']['class_name']}' : ''}'
                    ' · ${_card!['exam']?['name'] ?? ''}',
                    style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white70 : Colors.black54),
                  ),
                  const SizedBox(height: 14),
                  Table(
                    border: TableBorder(
                      horizontalInside: BorderSide(
                          color: isDark ? Colors.white12 : Colors.black12),
                      bottom: BorderSide(
                          color: isDark ? Colors.white24 : Colors.black26),
                    ),
                    children: [
                      TableRow(
                        decoration: BoxDecoration(
                            color: (isDark ? Colors.white : Colors.black)
                                .withValues(alpha: 0.04)),
                        children: const [
                          _Head('Subject'),
                          _Head('Marks'),
                          _Head('Out of'),
                          _Head('Grade'),
                          _Head('Result'),
                        ],
                      ),
                      ...(_card!['subjects'] is List
                              ? (_card!['subjects'] as List)
                              : const [])
                          .map((raw) {
                        final subject = raw as Map<String, dynamic>;
                        return TableRow(children: [
                          _Cell(subject['subject']?.toString() ?? ''),
                          _Cell('${subject['marks_obtained']}'),
                          _Cell('${subject['max_marks']}'),
                          _Cell(subject['grade_letter']?.toString() ?? ''),
                          _Cell(subject['passed'] == true ? 'Pass' : 'Fail'),
                        ]);
                      }),
                      TableRow(children: [
                        _Cell('Total', bold: true),
                        _Cell('${_card!['total_obtained']}', bold: true),
                        _Cell('${_card!['total_max']}', bold: true),
                        _Cell('', bold: true),
                        _Cell('${_card!['result']}'.toUpperCase(), bold: true),
                      ]),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 24,
                    runSpacing: 6,
                    children: [
                      _Fact('Percentage', '${_card!['percentage']}%'),
                      _Fact('Grade',
                          _card!['grade']?['grade']?.toString() ?? '-'),
                      _Fact('Scale',
                          _card!['grade_scale']?.toString() ?? 'not set'),
                      _Fact(
                          'Position',
                          _card!['position'] == null
                              ? '-'
                              : '${_card!['position']['position']} of ${_card!['position']['of']}'),
                      _Fact(
                          'Attendance',
                          _card!['attendance'] == null
                              ? 'not marked'
                              : '${_card!['attendance']['present']}/${_card!['attendance']['days']} days (${_card!['attendance']['percent']}%)'),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (canPrint)
                    FilledButton.icon(
                      onPressed: _busy ? null : _download,
                      icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                      label: Text(_busy ? 'Preparing' : 'Download PDF'),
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

class _Head extends StatelessWidget {
  const _Head(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      child: Text(text,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.text, {this.bold = false});
  final String text;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
      child: Text(text,
          style: TextStyle(
              fontSize: 12, fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(
                fontSize: 10,
                color: isDark ? Colors.white54 : Colors.black45)),
        Text(value, style: const TextStyle(fontSize: 13)),
      ],
    );
  }
}
