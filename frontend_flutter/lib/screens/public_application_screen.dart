import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/student_form_controls.dart';
import '../widgets/eduflow_icon.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/eduflow_search_select.dart';
import '../widgets/eduflow_date_picker.dart';
import 'package:flutter/material.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';

/// The public admission form a parent opens from a link, with no account.
///
/// Reachable at /apply/<school-slug> or ?apply=<school-slug>. It talks only to
/// the public endpoints, so it works while signed out and never touches the
/// school's private data.
class PublicApplicationScreen extends StatefulWidget {
  const PublicApplicationScreen({super.key, required this.slug});

  final String slug;

  @override
  State<PublicApplicationScreen> createState() =>
      _PublicApplicationScreenState();
}

class _PublicApplicationScreenState extends State<PublicApplicationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _studentName = TextEditingController();
  final _guardianName = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _previousSchool = TextEditingController();
  final _message = TextEditingController();

  bool _isLoading = true;
  bool _submitting = false;
  String? _loadError;
  String? _note;
  String _schoolName = '';
  String? _gender;
  int? _classId;
  List<dynamic> _classes = [];
  DateTime? _dob;
  String? _applicationNumber;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _studentName.dispose();
    _guardianName.dispose();
    _phone.dispose();
    _email.dispose();
    _previousSchool.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final res = await ApiService().get('/public/admissions/${widget.slug}');
      if (!mounted) return;
      final data = res is Map<String, dynamic> ? res : <String, dynamic>{};
      setState(() {
        _schoolName = data['school']?.toString() ?? 'School';
        _classes = data['classes'] is List ? data['classes'] as List : [];
        _note = data['note']?.toString();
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

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    try {
      final res = await ApiService().post('/public/admissions/${widget.slug}', {
        'student_name': _studentName.text.trim(),
        'phone': _phone.text.trim(),
        if (_guardianName.text.trim().isNotEmpty)
          'guardian_name': _guardianName.text.trim(),
        if (_email.text.trim().isNotEmpty) 'email': _email.text.trim(),
        if (_previousSchool.text.trim().isNotEmpty)
          'previous_school': _previousSchool.text.trim(),
        if (_message.text.trim().isNotEmpty) 'message': _message.text.trim(),
        if (_gender != null) 'gender': _gender,
        if (_classId != null) 'class_applied_id': _classId,
        if (_dob != null)
          'date_of_birth': _dob!.toIso8601String().split('T').first,
      });
      if (!mounted) return;
      setState(() {
        _applicationNumber =
            res is Map ? res['application_number']?.toString() : null;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(friendlyError(e))));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(
                MediaQuery.sizeOf(context).width < 600 ? 12 : 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: _isLoading
                  ? const Padding(
                      padding: EdgeInsets.all(60),
                      child: Center(child: EduFlowLoadingIndicator()),
                    )
                  : _loadError != null
                      ? _errorCard()
                      : _applicationNumber != null
                          ? _doneCard()
                          : _formCard(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _errorCard() {
    return EduFlowCard(
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('This form is not available',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(_loadError ?? '', style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 8),
            const Text(
              'Check the link you were given. If it looks right, the school may have closed admissions.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _doneCard() {
    return EduFlowCard(
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            EduFlowIcon(Icons.check_circle_rounded,
                color: Colors.green.shade600, size: 40),
            const SizedBox(height: 12),
            const Text('Application submitted',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text('Your application number is $_applicationNumber. '
                'Keep it: the school will quote it when they contact you on the phone number you gave.'),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () => setState(() {
                _applicationNumber = null;
                _studentName.clear();
                _guardianName.clear();
                _phone.clear();
                _email.clear();
                _previousSchool.clear();
                _message.clear();
                _gender = null;
                _classId = null;
                _dob = null;
              }),
              child: const Text('Submit another application'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _formCard() {
    return EduFlowCard(
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_schoolName,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              const Text('Admission application',
                  style: TextStyle(fontSize: 13)),
              const SizedBox(height: 20),
              TextFormField(
                controller: _studentName,
                decoration: const InputDecoration(
                    label: StudentFormLabel('Student name', required: true),
                    border: OutlineInputBorder()),
                autovalidateMode: AutovalidateMode.onUserInteraction,
                validator: (v) => (v ?? '').trim().length < 2
                    ? 'Enter the student\'s full name'
                    : null,
              ),
              const SizedBox(height: 12),
              LayoutBuilder(builder: (context, limits) {
                final compact = limits.maxWidth < 390;
                final width =
                    compact ? limits.maxWidth : (limits.maxWidth - 12) / 2;
                return Wrap(spacing: 12, runSpacing: 12, children: [
                  SizedBox(
                    width: width,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showEduFlowDatePicker(
                          context: context,
                          initialDate: _dob ?? DateTime(2015),
                          firstDate: DateTime(1990),
                          lastDate: DateTime.now(),
                        );
                        if (picked != null) setState(() => _dob = picked);
                      },
                      icon: const EduFlowIcon(Icons.calendar_today_rounded,
                          size: 16),
                      label: Text(_dob == null
                          ? 'Date of birth'
                          : _dob!.toIso8601String().split('T').first),
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: DropdownButtonFormField<String>(
                      initialValue: _gender,
                      decoration: const InputDecoration(
                          labelText: 'Gender', border: OutlineInputBorder()),
                      items: const [
                        DropdownMenuItem(value: 'male', child: Text('Male')),
                        DropdownMenuItem(
                            value: 'female', child: Text('Female')),
                        DropdownMenuItem(value: 'other', child: Text('Other')),
                      ],
                      onChanged: (v) => setState(() => _gender = v),
                    ),
                  ),
                ]);
              }),
              const SizedBox(height: 12),
              if (_classes.isNotEmpty)
                EduFlowSearchSelect<int>(
                  initialValue: _classId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                      labelText: 'Class applied for',
                      border: OutlineInputBorder()),
                  items: _classes.map((raw) {
                    final entry = raw as Map<String, dynamic>;
                    final label = [
                      entry['name']?.toString() ?? 'Class',
                      if (entry['section'] != null) entry['section'].toString(),
                    ].join(' - ');
                    return DropdownMenuItem<int>(
                        value: entry['id'] as int, child: Text(label));
                  }).toList(),
                  onChanged: (v) => setState(() => _classId = v),
                ),
              if (_classes.isNotEmpty) const SizedBox(height: 12),
              TextFormField(
                controller: _guardianName,
                decoration: const InputDecoration(
                    labelText: 'Parent or guardian name',
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                    label: StudentFormLabel('Phone number', required: true),
                    hintText: 'The school will call this number',
                    border: OutlineInputBorder()),
                autovalidateMode: AutovalidateMode.onUserInteraction,
                validator: (v) {
                  final digits = (v ?? '').replaceAll(RegExp(r'[^0-9]'), '');
                  return digits.length < 6 ? 'Enter a phone number' : null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                    labelText: 'Email (optional)',
                    border: OutlineInputBorder()),
                autovalidateMode: AutovalidateMode.onUserInteraction,
                validator: (v) {
                  final text = (v ?? '').trim();
                  if (text.isEmpty) return null;
                  return text.contains('@') ? null : 'Enter a valid email';
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _previousSchool,
                decoration: const InputDecoration(
                    labelText: 'Previous school (optional)',
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _message,
                maxLines: 3,
                decoration: const InputDecoration(
                    labelText: 'Anything the school should know (optional)',
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _submitting ? null : _submit,
                child: Text(_submitting ? 'Sending' : 'Submit application'),
              ),
              if (_note != null) ...[
                const SizedBox(height: 12),
                Text(_note!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? Colors.white60
                            : Colors.black54)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
