import '../widgets/eduflow_module_scaffold.dart';
import 'package:flutter/material.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../widgets/eduflow_toast.dart';

/// A student's transcript: every exam they sat, by year, with marks, grade and result.
///
/// This is the paper a transfer certificate or a board application needs, so it reads
/// as a document rather than a dashboard.
class TranscriptScreen extends StatefulWidget {
  const TranscriptScreen({super.key});

  @override
  State<TranscriptScreen> createState() => _TranscriptScreenState();
}

class _TranscriptScreenState extends State<TranscriptScreen> {
  List<dynamic> _students = [];
  Map<String, dynamic>? _student;
  Map<String, dynamic>? _transcript;
  bool _includeUnpublished = false;
  bool _isLoading = false;
  bool _loadingStudents = true;

  @override
  void initState() {
    super.initState();
    _loadStudents();
  }

  Future<void> _loadStudents() async {
    setState(() => _loadingStudents = true);
    try {
      final res = await ApiService().get('/students');
      if (!mounted) return;
      setState(() {
        _students = res is List ? res : [];
        _loadingStudents = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingStudents = false);
      _toast(friendlyError(e));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  Future<void> _load() async {
    final student = _student;
    if (student == null) return;
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().get(
        '/exams/students/${student['id']}/transcript',
        queryParams: {if (_includeUnpublished) 'include_unpublished': true},
      );
      if (!mounted) return;
      setState(() {
        _transcript = res is Map<String, dynamic> ? res : null;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _transcript = null;
        _isLoading = false;
      });
      _toast(friendlyError(e));
    }
  }

  String _label(Map<String, dynamic> s) {
    final cls = s['class_name']?.toString();
    final name = s['full_name']?.toString() ?? 'Student';
    return cls == null || cls.isEmpty ? name : '$name · $cls';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final exams = _transcript?['exams'] is List
        ? _transcript!['exams'] as List
        : <dynamic>[];
    final years = _transcript?['years'] is List
        ? _transcript!['years'] as List
        : <dynamic>[];
    final student = _transcript?['student'] as Map<String, dynamic>?;

    return EduFlowModuleScaffold(
      title: 'Transcripts',
      subtitle: 'Student exam results and academic history',
      icon: Icons.description_outlined,
      onReload: _student == null ? null : _load,
      body: _loadingStudents
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: MediaQuery.sizeOf(context).width < 600
                            ? double.infinity
                            : 380,
                        child: Autocomplete<Map<String, dynamic>>(
                          displayStringForOption: _label,
                          optionsBuilder: (value) {
                            final query = value.text.trim().toLowerCase();
                            final all = _students
                                .map((s) => s as Map<String, dynamic>)
                                .toList();
                            if (query.isEmpty) return all.take(20);
                            return all
                                .where((s) =>
                                    _label(s).toLowerCase().contains(query) ||
                                    (s['admission_number']?.toString() ?? '')
                                        .toLowerCase()
                                        .contains(query))
                                .take(20);
                          },
                          onSelected: (s) {
                            setState(() => _student = s);
                            _load();
                          },
                          fieldViewBuilder:
                              (context, controller, focusNode, onSubmit) {
                            return TextField(
                              controller: controller,
                              focusNode: focusNode,
                              decoration: const InputDecoration(
                                labelText: 'Student',
                                hintText:
                                    'Search by name, class or admission no',
                                isDense: true,
                                prefixIcon:
                                    Icon(Icons.person_search_rounded, size: 20),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 16),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Checkbox(
                            value: _includeUnpublished,
                            onChanged: (v) {
                              setState(() => _includeUnpublished = v ?? false);
                              if (_student != null) _load();
                            },
                          ),
                          const Flexible(
                              child: Text('Include unpublished exams',
                                  style: TextStyle(fontSize: 12))),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: _student == null
                        ? Center(
                            child: Text(
                              'Pick a student to see their transcript: every exam, subject, mark and the grade on your own scale.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 13,
                                  color:
                                      isDark ? Colors.white60 : Colors.black54),
                            ),
                          )
                        : _isLoading
                            ? const Center(child: CircularProgressIndicator())
                            : _transcript == null
                                ? Center(
                                    child: Text(
                                      'Could not load this transcript.',
                                      style: TextStyle(
                                          fontSize: 13,
                                          color: isDark
                                              ? Colors.white60
                                              : Colors.black54),
                                    ),
                                  )
                                : exams.isEmpty
                                    ? Center(
                                        child: Text(
                                          'No published exam results for this student yet.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                              fontSize: 13,
                                              color: isDark
                                                  ? Colors.white60
                                                  : Colors.black54),
                                        ),
                                      )
                                    : ListView(
                                        children: [
                                          _header(student, years),
                                          const SizedBox(height: 16),
                                          ...exams.map((e) => _examCard(
                                              e as Map<String, dynamic>,
                                              isDark)),
                                        ],
                                      ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _header(Map<String, dynamic>? student, List<dynamic> years) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final facts = <String>[
      if (student?['roll_number'] != null) 'Roll ${student!['roll_number']}',
      if (student?['admission_number'] != null)
        'Admission ${student!['admission_number']}',
      if (student?['date_of_birth'] != null)
        'DOB ${student!['date_of_birth'].toString().split('T').first}',
      if (_transcript?['grade_scale'] != null)
        'Graded on ${_transcript!['grade_scale']}',
    ];
    return EduFlowModuleCard(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(student?['name']?.toString() ?? 'Student',
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            if (facts.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(facts.join(' · '),
                  style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white60 : Colors.black54)),
            ],
            if (years.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: years.map((entry) {
                  final year = entry as Map<String, dynamic>;
                  return Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${year['year']} · ${year['exams']} exam(s)'
                      '${year['best_percentage'] == null ? '' : ' · best ${year['best_percentage']}%'}',
                      style: const TextStyle(fontSize: 11),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _examCard(Map<String, dynamic> exam, bool isDark) {
    final subjects =
        exam['subjects'] is List ? exam['subjects'] as List : <dynamic>[];
    final result = exam['result']?.toString();
    final published = exam['published'] == true;
    final start = exam['start_date']?.toString().split('T').first;
    return EduFlowModuleCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(exam['exam']?.toString() ?? 'Exam',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.bold)),
                ),
                if (!published)
                  Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('Unpublished',
                        style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.orange.shade900)),
                  ),
                if (result != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: (result == 'pass' ? Colors.green : Colors.red)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(result.toUpperCase(),
                        style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: result == 'pass'
                                ? Colors.green.shade800
                                : Colors.red.shade800)),
                  ),
              ],
            ),
            if (start != null)
              Text(start,
                  style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white54 : Colors.black45)),
            const SizedBox(height: 10),
            ...subjects.map((entry) {
              final subject = entry as Map<String, dynamic>;
              final marks = subject['marks_obtained'];
              final max = subject['max_marks'];
              final passed = subject['passed'] == true;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        subject['subject']?.toString() ?? 'Subject',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    if (subject['grade_letter'] != null)
                      SizedBox(
                        width: 44,
                        child: Text(subject['grade_letter'].toString(),
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                    SizedBox(
                      width: 90,
                      child: Text('$marks / $max',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 12,
                            color: passed
                                ? (isDark ? Colors.white : Colors.black87)
                                : Colors.red.shade700,
                          )),
                    ),
                  ],
                ),
              );
            }),
            const Divider(height: 20),
            Text(
              'Total ${exam['total_obtained']} / ${exam['total_max']}'
              ' · ${exam['percentage']}%'
              '${exam['grade'] == null ? '' : ' · grade ${exam['grade']}'}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
