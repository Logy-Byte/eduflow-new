import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_toast.dart';

/// Concessions and scholarships: a discount with a reason and who approved it.
///
/// The model and API already existed; this is the screen in front of them.
class ConcessionsScreen extends StatefulWidget {
  const ConcessionsScreen({super.key});

  @override
  State<ConcessionsScreen> createState() => _ConcessionsScreenState();
}

class _ConcessionsScreenState extends State<ConcessionsScreen> {
  bool _isLoading = true;
  bool _busy = false;
  List<Map<String, dynamic>> _rows = [];
  List<Map<String, dynamic>> _students = [];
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
        ApiService().get('/fees/concessions'),
        ApiService().get('/students'),
      ]);
      if (!mounted) return;
      setState(() {
        _rows = (results[0] is List ? results[0] as List : [])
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

  List<Map<String, dynamic>> get _filtered {
    final term = _search.text.trim().toLowerCase();
    if (term.isEmpty) return _rows;
    return _rows.where((row) {
      final name = row['student_name']?.toString().toLowerCase() ?? '';
      final reason = row['reason']?.toString().toLowerCase() ?? '';
      return name.contains(term) || reason.contains(term);
    }).toList();
  }

  Future<void> _add() async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _ConcessionDialog(students: _students),
    );
    if (values == null) return;
    setState(() => _busy = true);
    try {
      await ApiService().post('/fees/concessions', values);
      _toast('Concession recorded');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _money(dynamic value) {
    final amount = value is num ? value : num.tryParse('$value') ?? 0;
    return '₹${amount.toStringAsFixed(2)}';
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('fees.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'Concessions and scholarships',
      subtitle: 'Discounts and waivers, with the reason and who approved them',
      icon: Icons.volunteer_activism_outlined,
      onReload: _load,
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: _busy ? null : _add,
              icon: const Icon(Icons.add),
              label: const Text('Record a concession'),
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 320,
                    child: TextField(
                      controller: _search,
                      decoration: const InputDecoration(
                        labelText: 'Find a student or a reason',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: _filtered.isEmpty
                        ? Center(
                            child: Text(
                              'No concessions recorded. A concession is a scholarship, a discount or a waiver: it carries a reason, it reduces the invoice it is attached to, and it stays on the student\'s record with who approved it.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 13,
                                  color: isDark
                                      ? Colors.white60
                                      : Colors.black54),
                            ),
                          )
                        : ListView.separated(
                            itemCount: _filtered.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, i) {
                              final row = _filtered[i];
                              final kind = row['kind']?.toString() ?? 'amount';
                              final value = kind == 'percent'
                                  ? '${row['value']}%'
                                  : _money(row['value']);
                              return Card(
                                child: ListTile(
                                  leading: const Icon(
                                      Icons.volunteer_activism_outlined),
                                  title: Text(
                                    '${row['student_name'] ?? 'Student ${row['student_id']}'}'
                                    '${row['class_name'] != null ? ' · ${row['class_name']}' : ''}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold),
                                  ),
                                  subtitle: Text([
                                    '$value concession',
                                    if (row['reason'] != null)
                                      row['reason'].toString(),
                                    if ((row['applied_amount'] as num? ?? 0) > 0)
                                      'applied ${_money(row['applied_amount'])}'
                                    else
                                      'on record only',
                                    if (row['invoice_id'] != null)
                                      'invoice #${row['invoice_id']}',
                                  ].join(' · ')),
                                  trailing: Text(
                                    row['status']?.toString() ?? '',
                                    style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: row['status'] == 'approved'
                                            ? Colors.green
                                            : row['status'] == 'rejected'
                                                ? Colors.red
                                                : Colors.orange),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _ConcessionDialog extends StatefulWidget {
  const _ConcessionDialog({required this.students});

  final List<Map<String, dynamic>> students;

  @override
  State<_ConcessionDialog> createState() => _ConcessionDialogState();
}

class _ConcessionDialogState extends State<_ConcessionDialog> {
  final _formKey = GlobalKey<FormState>();
  final _value = TextEditingController();
  final _reason = TextEditingController();
  final _search = TextEditingController();
  int? _studentId;
  int? _invoiceId;
  String _kind = 'percent';
  List<Map<String, dynamic>> _invoices = [];
  bool _loadingInvoices = false;

  @override
  void dispose() {
    _value.dispose();
    _reason.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadInvoices(int studentId) async {
    setState(() {
      _loadingInvoices = true;
      _invoiceId = null;
      _invoices = [];
    });
    try {
      final res = await ApiService()
          .get('/fees/invoices', queryParams: {'student_id': studentId});
      if (!mounted) return;
      setState(() {
        _invoices = (res is List ? res : [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
        _loadingInvoices = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingInvoices = false);
    }
  }

  List<Map<String, dynamic>> get _filteredStudents {
    final term = _search.text.trim().toLowerCase();
    if (term.isEmpty) return widget.students;
    return widget.students.where((s) {
      final name = s['full_name']?.toString().toLowerCase() ?? '';
      final roll = s['roll_number']?.toString().toLowerCase() ?? '';
      return name.contains(term) || roll.contains(term);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Record a concession'),
      content: SizedBox(
        width: 500,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _search,
                  decoration: const InputDecoration(
                      labelText: 'Find the student',
                      prefixIcon: Icon(Icons.search)),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 120,
                  child: ListView.builder(
                    itemCount: _filteredStudents.length,
                    itemBuilder: (context, i) {
                      final student = _filteredStudents[i];
                      final id = student['id'] as int;
                      return RadioListTile<int>(
                        dense: true,
                        value: id,
                        // ignore: deprecated_member_use
                        groupValue: _studentId,
                        title: Text(student['full_name']?.toString() ?? '',
                            style: const TextStyle(fontSize: 13)),
                        // ignore: deprecated_member_use
                        onChanged: (v) {
                          setState(() => _studentId = v);
                          if (v != null) _loadInvoices(v);
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _kind,
                        decoration: const InputDecoration(labelText: 'Kind'),
                        items: const [
                          DropdownMenuItem(value: 'percent', child: Text('Percent')),
                          DropdownMenuItem(value: 'amount', child: Text('Amount')),
                        ],
                        onChanged: (v) => setState(() => _kind = v ?? 'percent'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _value,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                            labelText: _kind == 'percent' ? 'Percent' : 'Amount'),
                        validator: (v) {
                          final parsed = num.tryParse((v ?? '').trim());
                          if (parsed == null || parsed <= 0) {
                            return 'Enter a number above zero';
                          }
                          if (_kind == 'percent' && parsed > 100) {
                            return 'A percentage cannot be over 100';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _reason,
                  decoration: const InputDecoration(
                      labelText: 'Reason',
                      hintText: 'e.g. staff ward, merit scholarship, sibling'),
                ),
                const SizedBox(height: 10),
                if (_loadingInvoices)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: LinearProgressIndicator(),
                  )
                else
                  DropdownButtonFormField<int?>(
                    initialValue: _invoiceId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                        labelText: 'Apply to an invoice (optional)'),
                    items: [
                      const DropdownMenuItem<int?>(
                          value: null, child: Text('On record only')),
                      ..._invoices.map((invoice) {
                        final total = invoice['total_amount'];
                        return DropdownMenuItem<int?>(
                          value: invoice['id'] as int,
                          child: Text(
                            '#${invoice['id']} · ${invoice['status'] ?? ''} · ₹$total',
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }),
                    ],
                    onChanged: (v) => setState(() => _invoiceId = v),
                  ),
                const SizedBox(height: 6),
                const Text(
                  'Attached to an invoice, the concession reduces what is owed straight away. On record only, it stays on the student\'s file.',
                  style: TextStyle(fontSize: 11),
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
            if (_studentId == null) {
              EduFlowToast.show(context, 'Choose the student');
              return;
            }
            Navigator.pop(context, {
              'student_id': _studentId,
              'kind': _kind,
              'value': num.parse(_value.text.trim()),
              if (_reason.text.trim().isNotEmpty)
                'reason': _reason.text.trim(),
              if (_invoiceId != null) 'invoice_id': _invoiceId,
            });
          },
          child: const Text('Record'),
        ),
      ],
    );
  }
}
