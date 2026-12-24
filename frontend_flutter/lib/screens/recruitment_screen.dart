import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';

/// Recruitment and onboarding: a vacancy, the applicants, and the hire.
class RecruitmentScreen extends StatefulWidget {
  const RecruitmentScreen({super.key});

  @override
  State<RecruitmentScreen> createState() => _RecruitmentScreenState();
}

class _RecruitmentScreenState extends State<RecruitmentScreen> {
  static const _tabs = ['Vacancies', 'Applicants'];

  String _tab = 'Vacancies';
  bool _isLoading = true;
  bool _busy = false;
  List<Map<String, dynamic>> _vacancies = [];
  List<Map<String, dynamic>> _applicants = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        ApiService().get('/recruitment/vacancies'),
        ApiService().get('/recruitment/applicants'),
      ]);
      if (!mounted) return;
      setState(() {
        _vacancies = (results[0] is List ? results[0] as List : [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
        _applicants = (results[1] is List ? results[1] as List : [])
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

  Future<void> _openVacancy() async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => const _VacancyDialog(),
    );
    if (values == null) return;
    setState(() => _busy = true);
    try {
      await ApiService().post('/recruitment/vacancies', values);
      _toast('Vacancy opened');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addApplicant() async {
    final open = _vacancies.where((v) => v['status'] == 'open').toList();
    if (open.isEmpty) {
      _toast('Open a vacancy first');
      return;
    }
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _ApplicantDialog(vacancies: open),
    );
    if (values == null) return;
    setState(() => _busy = true);
    try {
      await ApiService().post('/recruitment/applicants', values);
      _toast('Applicant added');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setStatus(Map<String, dynamic> applicant, String status) async {
    try {
      await ApiService()
          .patch('/recruitment/applicants/${applicant['id']}', {'status': status});
      _toast('Moved to $status');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _hire(Map<String, dynamic> applicant) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hire ${applicant['full_name']}?'),
        content: const Text(
            'This creates their staff account, inactive, with a password nobody is told. They cannot sign in until the office activates the account and sets a password. Their documents then go under Staff documents.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hire'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ApiService()
          .post('/recruitment/applicants/${applicant['id']}/hire', {});
      _toast('Hired. Activate the account when they join.');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setVacancyStatus(Map<String, dynamic> vacancy, String status) async {
    try {
      await ApiService()
          .patch('/recruitment/vacancies/${vacancy['id']}', {'status': status});
      _toast('Vacancy $status');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  static String _day(dynamic value) {
    if (value == null) return '';
    return value.toString().split('T').first;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('settings.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'Recruitment',
      subtitle: 'Vacancies, applicants and the hire',
      icon: Icons.person_search_rounded,
      onReload: _load,
      floatingActionButton: !canManage
          ? null
          : _tab == 'Vacancies'
              ? FloatingActionButton.extended(
                  onPressed: _busy ? null : _openVacancy,
                  icon: const Icon(Icons.add),
                  label: const Text('Open a vacancy'),
                )
              : FloatingActionButton.extended(
                  onPressed: _busy ? null : _addApplicant,
                  icon: const Icon(Icons.add),
                  label: const Text('Add an applicant'),
                ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(24),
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
                    child: _tab == 'Vacancies'
                        ? _vacancyList(canManage, isDark)
                        : _applicantList(canManage, isDark),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _vacancyList(bool canManage, bool isDark) {
    if (_vacancies.isEmpty) {
      return Center(
        child: Text(
          'No vacancies yet. A vacancy is the post, the subjects, the qualification and how many people you need; applicants sit under it.',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 13, color: isDark ? Colors.white60 : Colors.black54),
        ),
      );
    }
    return ListView.separated(
      itemCount: _vacancies.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final vacancy = _vacancies[i];
        final status = vacancy['status']?.toString() ?? 'open';
        final colour = status == 'open'
            ? Colors.green
            : status == 'on_hold'
                ? Colors.orange
                : Colors.grey;
        return Card(
          child: ListTile(
            leading: Icon(Icons.work_outline_rounded, color: colour),
            title: Text(vacancy['title']?.toString() ?? 'Post',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text([
              '${vacancy['positions'] ?? 1} position(s)',
              '${vacancy['applicants'] ?? 0} applicant(s)',
              if (vacancy['qualification'] != null) vacancy['qualification'].toString(),
              if (vacancy['closes_on'] != null) 'closes ${_day(vacancy['closes_on'])}',
            ].join(' · ')),
            trailing: canManage
                ? PopupMenuButton<String>(
                    onSelected: (value) => _setVacancyStatus(vacancy, value),
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: 'open', child: Text('Open')),
                      PopupMenuItem(value: 'on_hold', child: Text('Hold')),
                      PopupMenuItem(value: 'closed', child: Text('Close')),
                    ],
                  )
                : Text(status,
                    style: TextStyle(
                        fontSize: 11, fontWeight: FontWeight.bold, color: colour)),
          ),
        );
      },
    );
  }

  Widget _applicantList(bool canManage, bool isDark) {
    if (_applicants.isEmpty) {
      return Center(
        child: Text(
          'No applicants yet. Add one against a vacancy and move them along: shortlisted, interviewed, offered, hired.',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 13, color: isDark ? Colors.white60 : Colors.black54),
        ),
      );
    }
    return ListView.separated(
      itemCount: _applicants.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final applicant = _applicants[i];
        final status = applicant['status']?.toString() ?? 'applied';
        final colour = status == 'hired'
            ? Colors.green
            : status == 'rejected'
                ? Colors.red
                : status == 'offered'
                    ? Colors.blue
                    : Colors.orange;
        return Card(
          child: ListTile(
            leading: Icon(Icons.person_outline_rounded, color: colour),
            title: Text(applicant['full_name']?.toString() ?? 'Applicant',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text([
              applicant['vacancy_title']?.toString() ?? '',
              applicant['phone']?.toString() ?? '',
              if (applicant['qualification'] != null) applicant['qualification'].toString(),
              if (applicant['experience_years'] != null)
                '${applicant['experience_years']} yr',
              status,
            ].where((s) => s.isNotEmpty).join(' · ')),
            trailing: !canManage
                ? null
                : status == 'hired'
                    ? const Text('Hired',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.green))
                    : PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'hire') {
                            _hire(applicant);
                          } else {
                            _setStatus(applicant, value);
                          }
                        },
                        itemBuilder: (context) => const [
                          PopupMenuItem(value: 'shortlisted', child: Text('Shortlist')),
                          PopupMenuItem(value: 'interviewed', child: Text('Interviewed')),
                          PopupMenuItem(value: 'offered', child: Text('Offer')),
                          PopupMenuItem(value: 'hire', child: Text('Hire')),
                          PopupMenuItem(value: 'rejected', child: Text('Reject')),
                        ],
                      ),
          ),
        );
      },
    );
  }
}

class _VacancyDialog extends StatefulWidget {
  const _VacancyDialog();

  @override
  State<_VacancyDialog> createState() => _VacancyDialogState();
}

class _VacancyDialogState extends State<_VacancyDialog> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _subjects = TextEditingController();
  final _qualification = TextEditingController();
  final _positions = TextEditingController(text: '1');
  DateTime? _closes;

  @override
  void dispose() {
    _title.dispose();
    _subjects.dispose();
    _qualification.dispose();
    _positions.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Open a vacancy'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Post'),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Give the post a name' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _subjects,
                decoration: const InputDecoration(
                    labelText: 'Subjects (optional)',
                    hintText: 'e.g. Mathematics, Physics'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _qualification,
                decoration: const InputDecoration(
                    labelText: 'Qualification (optional)',
                    hintText: 'e.g. M.Sc, B.Ed'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _positions,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Positions'),
                      validator: (v) {
                        final n = int.tryParse((v ?? '').trim());
                        return n == null || n < 1 ? 'At least one' : null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _closes ?? DateTime.now(),
                          firstDate: DateTime.now(),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) setState(() => _closes = picked);
                      },
                      icon: const Icon(Icons.event_rounded, size: 16),
                      label: Text(_closes == null
                          ? 'Closes on'
                          : _closes!.toIso8601String().split('T').first),
                    ),
                  ),
                ],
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
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, {
              'title': _title.text.trim(),
              'positions': int.parse(_positions.text.trim()),
              if (_subjects.text.trim().isNotEmpty) 'subjects': _subjects.text.trim(),
              if (_qualification.text.trim().isNotEmpty)
                'qualification': _qualification.text.trim(),
              if (_closes != null)
                'closes_on': _closes!.toIso8601String().split('T').first,
            });
          },
          child: const Text('Open'),
        ),
      ],
    );
  }
}

class _ApplicantDialog extends StatefulWidget {
  const _ApplicantDialog({required this.vacancies});

  final List<Map<String, dynamic>> vacancies;

  @override
  State<_ApplicantDialog> createState() => _ApplicantDialogState();
}

class _ApplicantDialogState extends State<_ApplicantDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _qualification = TextEditingController();
  final _experience = TextEditingController();
  int? _vacancyId;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _qualification.dispose();
    _experience.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add an applicant'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: _vacancyId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Vacancy'),
                  items: widget.vacancies
                      .map((vacancy) => DropdownMenuItem<int>(
                            value: vacancy['id'] as int,
                            child: Text(vacancy['title']?.toString() ?? 'Post',
                                overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => _vacancyId = v),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Full name'),
                  validator: (v) =>
                      (v ?? '').trim().length < 2 ? 'Enter the name' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone'),
                  validator: (v) {
                    final digits = (v ?? '').replaceAll(RegExp(r'[^0-9]'), '');
                    return digits.length < 6 ? 'Enter a phone number' : null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                      labelText: 'Email',
                      helperText: 'Needed before they can be hired'),
                  validator: (v) {
                    final text = (v ?? '').trim();
                    if (text.isEmpty) return null;
                    return text.contains('@') ? null : 'Enter a valid email';
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _qualification,
                        decoration:
                            const InputDecoration(labelText: 'Qualification'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _experience,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Years of experience'),
                      ),
                    ),
                  ],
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
            if (!_formKey.currentState!.validate()) return;
            if (_vacancyId == null) {
              EduFlowToast.show(context, 'Choose the vacancy');
              return;
            }
            Navigator.pop(context, {
              'vacancy_id': _vacancyId,
              'full_name': _name.text.trim(),
              'phone': _phone.text.trim(),
              if (_email.text.trim().isNotEmpty) 'email': _email.text.trim(),
              if (_qualification.text.trim().isNotEmpty)
                'qualification': _qualification.text.trim(),
              if (num.tryParse(_experience.text.trim()) != null)
                'experience_years': num.parse(_experience.text.trim()),
            });
          },
          child: const Text('Add'),
        ),
      ],
    );
  }
}
