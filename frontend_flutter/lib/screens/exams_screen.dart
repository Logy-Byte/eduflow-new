import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../state/auth_provider.dart';
import '../widgets/crud_dialogs.dart';
import '../widgets/exam_form.dart';
import '../core/friendly_error.dart';

class ExamsScreen extends StatefulWidget {
  const ExamsScreen({super.key});

  @override
  State<ExamsScreen> createState() => _ExamsScreenState();
}

class _ExamsScreenState extends State<ExamsScreen> {
  List<dynamic> _exams = [];
  bool _isLoading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadExams();
  }

  Future<void> _loadExams() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final res = await ApiService().get('/exams');
      if (!mounted) return;
      setState(() {
        _exams = res is List ? res : [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = friendlyError(e);
      });
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _saveExam({Map<String, dynamic>? existing}) async {
    final values = await showExamForm(context, initial: existing);
    if (values == null) return;
    try {
      if (existing == null) {
        await ApiService().post('/exams', values);
      } else {
        await ApiService().put('/exams/${existing['id']}', values);
      }
      _toast(existing == null ? 'Exam added' : 'Exam saved');
      await _loadExams();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _deleteExam(Map<String, dynamic> ex) async {
    final ok = await confirmDelete(
      context,
      title: 'Delete exam?',
      message: 'Delete "${ex['name']}"? This cannot be undone. It is blocked while the exam has subject schedules.',
    );
    if (!ok) return;
    try {
      await ApiService().delete('/exams/${ex['id']}');
      _toast('Exam deleted');
      await _loadExams();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final canManage = context.watch<AuthProvider>().hasPermission('exams.manage');
    return Scaffold(
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: () => _saveExam(),
              icon: const Icon(Icons.add),
              label: const Text('Add exam'),
            )
          : null,
      appBar: AppBar(
        title: const Text('Examinations, Schedules & Gradebook', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_loadError!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        OutlinedButton(onPressed: _loadExams, child: const Text('Try again')),
                      ],
                    ),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.all(24),
                  child: _exams.isEmpty
                      ? const Center(child: Text('No examinations scheduled.'))
                      : ListView.separated(
                          itemCount: _exams.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 12),
                          itemBuilder: (context, i) {
                            final ex = Map<String, dynamic>.from(_exams[i] as Map);
                            final published = ex['is_published'] == true;
                            return Card(
                              child: ListTile(
                                leading: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(Icons.assignment_turned_in_outlined, color: Theme.of(context).colorScheme.primary),
                                ),
                                title: Text(ex['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                                subtitle: Text(
                                    '${ex['start_date']} to ${ex['end_date']} • ${(ex['exam_type'] ?? 'term').toString().toUpperCase()} • ${published ? 'Published' : 'Not published'}'),
                                trailing: canManage
                                    ? PopupMenuButton<String>(
                                        onSelected: (v) => v == 'edit' ? _saveExam(existing: ex) : _deleteExam(ex),
                                        itemBuilder: (_) => const [
                                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                                        ],
                                      )
                                    : null,
                              ),
                            );
                          },
                        ),
                ),
    );
  }
}
