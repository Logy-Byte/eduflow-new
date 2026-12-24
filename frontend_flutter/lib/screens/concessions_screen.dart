import '../core/responsive_layout.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import 'package:flutter/material.dart';
import '../widgets/student_form_controls.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_scroll_fab.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_icon.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_edit_guard.dart';
import '../widgets/eduflow_search_select.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/service_directory_controls.dart';
import '../widgets/module_directory_row.dart';
import '../widgets/read_only_record_page.dart';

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
    final values = await showEduFlowForm<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _ConcessionDialog(students: _students),
    );
    if (values == null || !mounted) return;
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
    final shown = _filtered;

    return EduFlowModuleScaffold(
      title: 'Concessions and scholarships',
      maxContentWidth: EduFlowResponsive.directoryMaxWidth,
      subtitle: 'Discounts and waivers, with the reason and who approved them',
      icon: Icons.payments_outlined,
      onReload: _load,
      refreshEnabled: !_isLoading && !_busy,
      floatingActionButton: canManage
          ? EduFlowAdaptiveFab(
              onPressed: _busy ? null : _add,
              icon: const EduFlowIcon(Icons.add),
              label: const Text('Record a concession'),
            )
          : null,
      body: _isLoading
          ? const Center(child: EduFlowLoadingIndicator())
          : Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RoundedExpandableSearch(
                      initiallyExpanded: true,
                      hintText: 'Search concessions…',
                      tooltip: 'Search concessions',
                      onChanged: (q) => setState(() => _search.text = q)),
                  const SizedBox(height: 10),
                  Text('Records: ${shown.length}',
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 12),
                  Expanded(
                    child: shown.isEmpty
                        ? ServiceDirectoryEmpty(
                            icon: Icons.payments_outlined,
                            title: _search.text.isEmpty
                                ? 'No concessions recorded'
                                : 'No matching concessions',
                            message: _search.text.isEmpty
                                ? 'Record a scholarship, discount or waiver with a reason.'
                                : null)
                        : EduFlowPagedModuleList(
                            resetKey: _search.text,
                            totalItems: shown.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, i) {
                              final row = shown[i];
                              final kind = row['kind']?.toString() ?? 'amount';
                              final value = kind == 'percent'
                                  ? '${row['value']}%'
                                  : _money(row['value']);
                              final title = row['student_name']?.toString() ??
                                  'Student name unavailable';
                              void open([Object? identity]) =>
                                  showReadOnlyRecord(context,
                                      titleHeroTag: identity,
                                      heading: 'Concession details',
                                      title: title,
                                      icon: kind == 'percent'
                                          ? Icons.percent_rounded
                                          : Icons.payments_outlined,
                                      fields: {
                                        'Class': row['class_name'],
                                        'Concession': '$value',
                                        'Approved by':
                                            row['approved_by_name'] ??
                                                row['approver_name'],
                                        'Reason': row['reason'],
                                        'Applied amount':
                                            (row['applied_amount'] as num? ??
                                                        0) >
                                                    0
                                                ? _money(row['applied_amount'])
                                                : 'On record only',
                                        'Invoice': row['invoice_id'],
                                        'Status': row['status'],
                                      });
                              return ModuleDirectoryRow(
                                title: title,
                                icon: kind == 'percent'
                                    ? Icons.percent_rounded
                                    : Icons.payments_outlined,
                                caption:
                                    "$value concession · ${row['status'] ?? ''}",
                                captionColor: row['status'] == 'approved'
                                    ? (isDark
                                        ? Colors.green.shade300
                                        : Colors.green.shade800)
                                    : row['status'] == 'rejected'
                                        ? (isDark
                                            ? Colors.red.shade300
                                            : Colors.red.shade800)
                                        : null,
                                menuTooltip: 'Concession actions',
                                onOpenWithIdentity: open,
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
  int? _studentId;
  int? _invoiceId;
  String _kind = 'percent';
  List<Map<String, dynamic>> _invoices = [];
  bool _loadingInvoices = false;

  @override
  void dispose() {
    _value.dispose();
    _reason.dispose();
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
      if (!mounted || _studentId != studentId) return;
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

  @override
  Widget build(BuildContext context) {
    return EduFlowDirtyGuard(
        dirty: _studentId != null ||
            _reason.text.isNotEmpty ||
            _value.text.isNotEmpty,
        child: EduFlowFormSheet(
          title: 'Record a concession',
          icon: Icons.payments_outlined,
          body: Form(
            key: _formKey,
            onChanged: () => setState(() {}),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  EduFlowSearchSelect<int>(
                    value: _studentId,
                    validator: (v) => v == null ? 'Choose the student' : null,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    decoration: const InputDecoration(
                        label: StudentFormLabel('Find the student',
                            required: true),
                        prefixIcon: EduFlowIcon(Icons.search)),
                    items: widget.students
                        .map((student) => DropdownMenuItem<int>(
                            value: student['id'] as int,
                            child: Text(
                                '${student['full_name']} · ${student['roll_number'] ?? ''}')))
                        .toList(),
                    onChanged: (v) {
                      setState(() => _studentId = v);
                      if (v != null) _loadInvoices(v);
                    },
                    searchLabelBuilder: (entry) =>
                        (entry.child as Text).data ?? '',
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: EduFlowSearchSelect<String>(
                          initialValue: _kind,
                          decoration: const InputDecoration(labelText: 'Kind'),
                          items: const [
                            DropdownMenuItem(
                                value: 'percent', child: Text('Percent')),
                            DropdownMenuItem(
                                value: 'amount', child: Text('Amount')),
                          ],
                          onChanged: (v) =>
                              setState(() => _kind = v ?? 'percent'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: _value,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                              label: StudentFormLabel(
                                  _kind == 'percent' ? 'Percent' : 'Amount',
                                  required: true)),
                          validator: (v) {
                            final parsed = num.tryParse((v ?? '').trim());
                            if (parsed == null ||
                                !parsed.isFinite ||
                                parsed <= 0) {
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
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    validator: (v) => (v ?? '').trim().isEmpty
                        ? 'Enter the concession reason'
                        : null,
                    decoration: const InputDecoration(
                        label: StudentFormLabel('Reason', required: true),
                        hintText:
                            'e.g. staff ward, merit scholarship, sibling'),
                  ),
                  const SizedBox(height: 10),
                  if (_loadingInvoices)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: LinearProgressIndicator(),
                    )
                  else
                    EduFlowSearchSelect<int?>(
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
          actions: [
            TextButton(
              onPressed: () => Navigator.maybePop(context),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              icon: const EduFlowIcon(Icons.check_rounded),
              onPressed: _studentId == null ||
                      _reason.text.trim().isEmpty ||
                      (num.tryParse(_value.text.trim())?.isFinite != true) ||
                      (num.tryParse(_value.text.trim()) ?? 0) <= 0 ||
                      (_kind == 'percent' &&
                          (num.tryParse(_value.text.trim()) ?? 0) > 100)
                  ? null
                  : () {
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
              label: const Text('Record'),
            ),
          ],
        ));
  }
}
