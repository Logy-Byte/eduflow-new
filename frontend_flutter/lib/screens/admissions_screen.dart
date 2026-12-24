import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';

/// Admissions: applications, the merit list, and confirming a seat with the fee.
class AdmissionsScreen extends StatefulWidget {
  const AdmissionsScreen({super.key});

  @override
  State<AdmissionsScreen> createState() => _AdmissionsScreenState();
}

class _AdmissionsScreenState extends State<AdmissionsScreen> {
  static const _tabs = ['Applications', 'Merit list'];

  String _tab = 'Applications';
  bool _isLoading = true;
  bool _busy = false;
  List<Map<String, dynamic>> _applications = [];
  List<Map<String, dynamic>> _merit = [];
  List<Map<String, dynamic>> _classes = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        ApiService().get('/admissions/applications'),
        ApiService().get('/admissions/merit'),
        ApiService().get('/classes'),
      ]);
      if (!mounted) return;
      setState(() {
        _applications = (results[0] is List ? results[0] as List : [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
        _merit = (results[1] is List ? results[1] as List : [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
        _classes = (results[2] is List ? results[2] as List : [])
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

  Future<void> _decide(Map<String, dynamic> application, String status) async {
    try {
      await ApiService().put('/admissions/applications/${application['id']}',
          {'status': status});
      _toast('Marked $status');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _confirmSeat(Map<String, dynamic> application) async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _AdmitDialog(
        application: application,
        classes: _classes,
      ),
    );
    if (values == null) return;
    setState(() => _busy = true);
    try {
      final res = await ApiService()
          .post('/admissions/applications/${application['id']}/admit', values);
      if (!mounted) return;
      final number = res is Map ? res['invoice_number'] : null;
      _toast('Seat confirmed. Admission fee $number raised.');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _day(dynamic value) {
    if (value == null) return '';
    return value.toString().split('T').first;
  }

  static Color _statusColour(String status) {
    switch (status) {
      case 'admitted':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      case 'offered':
        return Colors.blue;
      case 'test':
      case 'interview':
        return Colors.orange;
      default:
        return Colors.blueGrey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('students.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'Admissions',
      subtitle: 'Applications, the merit list and seat confirmation',
      icon: Icons.how_to_reg_rounded,
      onReload: _load,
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
                    child: _tab == 'Applications'
                        ? _applicationList(canManage, isDark)
                        : _meritList(isDark),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _applicationList(bool canManage, bool isDark) {
    if (_applications.isEmpty) {
      return Center(
        child: Text(
          'No applications yet. An application comes in from the office or from the public form, and ends with a seat confirmed and the admission fee raised in one action.',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 13, color: isDark ? Colors.white60 : Colors.black54),
        ),
      );
    }
    return ListView.separated(
      itemCount: _applications.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final application = _applications[i];
        final status = application['status']?.toString() ?? 'submitted';
        final colour = _statusColour(status);
        final admitted = application['student_id'] != null;
        return Card(
          child: ListTile(
            leading: Icon(
                admitted ? Icons.check_circle_rounded : Icons.assignment_outlined,
                color: colour),
            title: Text(
              '${application['student_name'] ?? 'Applicant'} · ${application['application_number'] ?? ''}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text([
              if (application['class_applied_name'] != null)
                application['class_applied_name'].toString(),
              if (application['phone'] != null) application['phone'].toString(),
              application['quota']?.toString() ?? 'general',
              status,
              if (application['seat_status'] != null &&
                  application['seat_status'] != 'none')
                'seat ${application['seat_status']}',
              if (application['score'] != null) 'score ${application['score']}',
            ].where((s) => s.isNotEmpty).join(' · ')),
            trailing: !canManage
                ? null
                : admitted
                    ? const Text('Admitted',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.green))
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: _busy ? null : () => _confirmSeat(application),
                            child: const Text('Confirm seat'),
                          ),
                          PopupMenuButton<String>(
                            onSelected: (value) => _decide(application, value),
                            itemBuilder: (context) => const [
                              PopupMenuItem(value: 'test', child: Text('Call for test')),
                              PopupMenuItem(value: 'interview', child: Text('Interview')),
                              PopupMenuItem(value: 'offered', child: Text('Offer a seat')),
                              PopupMenuItem(value: 'rejected', child: Text('Reject')),
                            ],
                          ),
                        ],
                      ),
          ),
        );
      },
    );
  }

  Widget _meritList(bool isDark) {
    if (_merit.isEmpty) {
      return Center(
        child: Text(
          'No scored applications yet. The merit list ranks applicants by score, highest first, with unscored ones last.',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 13, color: isDark ? Colors.white60 : Colors.black54),
        ),
      );
    }
    return ListView.separated(
      itemCount: _merit.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final row = _merit[i];
        return Card(
          child: ListTile(
            dense: true,
            leading: CircleAvatar(
              radius: 14,
              child: Text('${row['rank'] ?? i + 1}',
                  style: const TextStyle(fontSize: 11)),
            ),
            title: Text(row['student_name']?.toString() ?? '',
                style: const TextStyle(fontSize: 13)),
            subtitle: Text([
              row['application_number']?.toString() ?? '',
              row['quota']?.toString() ?? 'general',
              if (row['class_applied_name'] != null)
                row['class_applied_name'].toString(),
              if (row['created_at'] != null) _day(row['created_at']),
            ].where((s) => s.isNotEmpty).join(' · '),
                style: const TextStyle(fontSize: 11)),
            trailing: Text(
              row['score'] == null ? 'not scored' : '${row['score']}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
        );
      },
    );
  }
}

class _AdmitDialog extends StatefulWidget {
  const _AdmitDialog({required this.application, required this.classes});

  final Map<String, dynamic> application;
  final List<Map<String, dynamic>> classes;

  @override
  State<_AdmitDialog> createState() => _AdmitDialogState();
}

class _AdmitDialogState extends State<_AdmitDialog> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _admissionNumber = TextEditingController();
  final _fee = TextEditingController();
  final _feeTitle = TextEditingController(text: 'Admission fee');
  int? _classId;
  DateTime _due = DateTime.now().add(const Duration(days: 14));

  @override
  void initState() {
    super.initState();
    _email.text = widget.application['email']?.toString() ?? '';
    _classId = widget.application['class_applied_id'] as int?;
  }

  @override
  void dispose() {
    _email.dispose();
    _admissionNumber.dispose();
    _fee.dispose();
    _feeTitle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Confirm the seat for ${widget.application['student_name'] ?? 'this child'}'),
      content: SizedBox(
        width: 500,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'This creates the student, allots the seat and raises the admission fee together. The student login is created inactive until the office sets a password for the family.',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: _classId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Joining class'),
                  items: widget.classes.map((schoolClass) {
                    final label = [
                      schoolClass['name']?.toString() ?? 'Class',
                      if (schoolClass['section'] != null)
                        schoolClass['section'].toString(),
                    ].join(' - ');
                    return DropdownMenuItem<int>(
                        value: schoolClass['id'] as int, child: Text(label));
                  }).toList(),
                  onChanged: (v) => setState(() => _classId = v),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                      labelText: 'Student email for the login'),
                  validator: (v) {
                    final text = (v ?? '').trim();
                    if (text.isEmpty) return 'An email is needed for the account';
                    return text.contains('@') ? null : 'Enter a valid email';
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _admissionNumber,
                  decoration:
                      const InputDecoration(labelText: 'Admission number (optional)'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _feeTitle,
                        decoration: const InputDecoration(labelText: 'Fee head'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _fee,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Amount', prefixText: '₹ '),
                        validator: (v) {
                          final amount = num.tryParse((v ?? '').trim());
                          return amount == null || amount <= 0
                              ? 'Enter an amount'
                              : null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _due,
                      firstDate: DateTime.now(),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) setState(() => _due = picked);
                  },
                  icon: const Icon(Icons.event_rounded, size: 16),
                  label: Text('Due ${_due.toIso8601String().split('T').first}'),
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
            if (_classId == null) {
              EduFlowToast.show(context, 'Choose the joining class');
              return;
            }
            Navigator.pop(context, {
              'class_id': _classId,
              'email': _email.text.trim(),
              'fee_amount': num.parse(_fee.text.trim()),
              'fee_title': _feeTitle.text.trim().isEmpty
                  ? 'Admission fee'
                  : _feeTitle.text.trim(),
              'fee_due_date': _due.toIso8601String().split('T').first,
              if (_admissionNumber.text.trim().isNotEmpty)
                'admission_number': _admissionNumber.text.trim(),
            });
          },
          child: const Text('Confirm and raise the fee'),
        ),
      ],
    );
  }
}
