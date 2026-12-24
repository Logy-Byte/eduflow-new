import '../widgets/eduflow_date_picker.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../core/save_text_file.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_icon.dart';

/// Accounting export: the day book a school's accountant posts from.
class AccountingScreen extends StatefulWidget {
  const AccountingScreen({super.key});

  @override
  State<AccountingScreen> createState() => _AccountingScreenState();
}

class _AccountingScreenState extends State<AccountingScreen> {
  bool _isLoading = true;
  bool _busy = false;
  DateTime _end = DateTime.now();
  DateTime _start = DateTime.now().subtract(const Duration(days: 30));
  Map<String, dynamic> _summary = {};
  String? _loadError;
  bool get _validRange => !_end.isBefore(_start);
  String _dateLabel(DateTime date) => DateFormat('d MMM yyyy').format(date);

  String _iso(DateTime value) => value.toIso8601String().split('T').first;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!_validRange) return;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final res = await ApiService().get('/accounting/day-book/summary',
          queryParams: {'start': _iso(_start), 'end': _iso(_end)});
      if (!mounted) return;
      setState(() {
        _summary = res is Map<String, dynamic> ? res : {};
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = friendlyError(e);
      });
      _toast(_loadError!);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  Future<void> _download() async {
    if (!_validRange || _isLoading || _loadError != null) return;
    setState(() => _busy = true);
    try {
      final csv = await ApiService().getText('/accounting/day-book',
          queryParams: {'start': _iso(_start), 'end': _iso(_end)});
      final saved = await saveTextFile(
          'day-book-${_iso(_start)}-to-${_iso(_end)}.csv', csv);
      if (!mounted) return;
      _toast('Saved $saved');
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _money(dynamic value) {
    final amount = value is num ? value : num.tryParse('$value') ?? 0;
    return NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2)
        .format(amount);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canRead = auth.hasPermission('fees.manage') ||
        auth.hasPermission('fees.collect') ||
        auth.hasPermission('reports.view');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final byMode =
        _summary['by_mode'] is Map ? _summary['by_mode'] as Map : const {};
    final byDay =
        _summary['by_day'] is Map ? _summary['by_day'] as Map : const {};
    return EduFlowModuleScaffold(
      title: 'Accounting export',
      subtitle: 'A day book of fee receipts for the accountant',
      icon: Icons.receipt_long_rounded,
      onReload: _load,
      refreshEnabled: !_isLoading && !_busy,
      body: _isLoading
          ? const Center(child: EduFlowLoadingIndicator())
          : Padding(
              padding: const EdgeInsets.all(16),
              child: ListView(
                children: [
                  EduFlowModuleCard(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Date range',
                              style: TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 12),
                          LayoutBuilder(
                              builder: (context, bounds) => Wrap(
                                    alignment: bounds.maxWidth >= 600
                                        ? WrapAlignment.spaceBetween
                                        : WrapAlignment.start,
                                    spacing: 12,
                                    runSpacing: 12,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      OutlinedButton.icon(
                                        onPressed: () async {
                                          final picked =
                                              await showEduFlowDatePicker(
                                            context: context,
                                            initialDate: _start,
                                            firstDate: DateTime(2015),
                                            lastDate: _end,
                                          );
                                          if (picked != null && mounted) {
                                            setState(() => _start = picked);
                                            await _load();
                                          }
                                        },
                                        icon: const EduFlowIcon(
                                            Icons.calendar_today_rounded,
                                            size: 16),
                                        label:
                                            Text('From ${_dateLabel(_start)}'),
                                      ),
                                      OutlinedButton.icon(
                                        onPressed: () async {
                                          final picked =
                                              await showEduFlowDatePicker(
                                            context: context,
                                            initialDate: _end,
                                            firstDate: _start,
                                            lastDate: DateTime(2100),
                                          );
                                          if (picked != null && mounted) {
                                            setState(() => _end = picked);
                                            await _load();
                                          }
                                        },
                                        icon: const EduFlowIcon(
                                            Icons.calendar_today_rounded,
                                            size: 16),
                                        label: Text('To ${_dateLabel(_end)}'),
                                      ),
                                      if (canRead)
                                        FilledButton.icon(
                                          onPressed: _busy ||
                                                  !_validRange ||
                                                  _loadError != null
                                              ? null
                                              : _download,
                                          icon: const EduFlowIcon(
                                              Icons.download_rounded,
                                              size: 18),
                                          label:
                                              const Text('Download day book'),
                                        ),
                                    ],
                                  )),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_loadError != null)
                    EduFlowModuleCard(
                        child: Padding(
                            padding: const EdgeInsets.all(16),
                            child:
                                Text('Could not load receipts. $_loadError')))
                  else
                    EduFlowModuleCard(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('What this range adds up to',
                                style: TextStyle(fontWeight: FontWeight.bold)),
                            const SizedBox(height: 10),
                            _AccountingFacts(facts: [
                              _Fact('Receipts', '${_summary['receipts'] ?? 0}'),
                              _Fact('Total', _money(_summary['total'])),
                              _Fact('Voided',
                                  '${_summary['voided'] ?? 0} receipts · ${_money(_summary['voided_total'])}'),
                            ]),
                            if (byMode.isNotEmpty) ...[
                              const SizedBox(height: 14),
                              const Text('By payment mode',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold)),
                              const SizedBox(height: 6),
                              _AccountingBreakdown(
                                rows: byMode.entries
                                    .map((entry) => (
                                          entry.key
                                              .toString()
                                              .replaceAll('_', ' '),
                                          _money(entry.value)
                                        ))
                                    .toList(),
                              ),
                            ],
                            if (byDay.isNotEmpty) ...[
                              const SizedBox(height: 14),
                              const Text('By day',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold)),
                              const SizedBox(height: 6),
                              _AccountingBreakdown(
                                rows: byDay.entries
                                    .map((entry) => (
                                          entry.key.toString(),
                                          _money(entry.value)
                                        ))
                                    .toList(),
                              ),
                            ],
                            const SizedBox(height: 14),
                            Text(
                              'The day book is a CSV: date, voucher number, type, narration with the student, class and invoice, ledger, debit, credit, mode, reference and void reason. A voided receipt stays in the book, reversed, with the reason. It is not a Tally XML import file: that format belongs to a licensed product and guessing at it would mis-post silently.',
                              style: TextStyle(
                                  fontSize: 12,
                                  color:
                                      isDark ? Colors.white60 : Colors.black54),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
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
                fontSize: 10, color: isDark ? Colors.white54 : Colors.black45)),
        Text(value,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
      ],
    );
  }
}

/// Natural-width facts on a narrow phone; a balanced three-up arrangement
/// when the accountant has enough actual content width.
class _AccountingFacts extends StatelessWidget {
  const _AccountingFacts({required this.facts});
  final List<Widget> facts;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, bounds) {
          final wide = bounds.maxWidth >= 540 &&
              MediaQuery.textScalerOf(context).scale(14) <= 18;
          if (!wide) {
            return Wrap(spacing: 24, runSpacing: 12, children: facts);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < facts.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              Expanded(child: facts[i]),
            ],
          ]);
        },
      );
}

/// Keep existing labels and amounts, with monetary values right-aligned
/// inside each item. Wider surfaces get two readable columns of real rows,
/// rather than a skinny left-only list in a giant empty card.
class _AccountingBreakdown extends StatelessWidget {
  const _AccountingBreakdown({required this.rows});
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, bounds) {
          final columns = bounds.maxWidth >= 620 &&
                  MediaQuery.textScalerOf(context).scale(14) <= 18
              ? 2
              : 1;
          final width = (bounds.maxWidth - (columns - 1) * 12) / columns;
          final theme = Theme.of(context);
          return Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              for (final row in rows)
                SizedBox(
                  width: width,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                            child:
                                Text(row.$1, style: theme.textTheme.bodySmall)),
                        const SizedBox(width: 8),
                        Flexible(
                            child: Text(row.$2,
                                textAlign: TextAlign.end,
                                style: theme.textTheme.bodySmall
                                    ?.copyWith(fontWeight: FontWeight.w600))),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      );
}
