import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../core/save_text_file.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_toast.dart';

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

  String _iso(DateTime value) => value.toIso8601String().split('T').first;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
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
      setState(() => _isLoading = false);
      _toast(friendlyError(e));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  Future<void> _download() async {
    setState(() => _busy = true);
    try {
      final csv = await ApiService().getText('/accounting/day-book',
          queryParams: {'start': _iso(_start), 'end': _iso(_end)});
      final saved = await saveTextFile('day-book-${_iso(_start)}-to-${_iso(_end)}.csv', csv);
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
    return '₹${amount.toStringAsFixed(2)}';
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canRead = auth.hasPermission('fees.manage') ||
        auth.hasPermission('fees.collect') ||
        auth.hasPermission('reports.view');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final byMode = _summary['by_mode'] is Map ? _summary['by_mode'] as Map : const {};
    final byDay = _summary['by_day'] is Map ? _summary['by_day'] as Map : const {};
    return EduFlowModuleScaffold(
      title: 'Accounting export',
      subtitle: 'A day book of fee receipts for the accountant',
      icon: Icons.receipt_long_rounded,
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
                          const Text('Date range',
                              style: TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: _start,
                                    firstDate: DateTime(2015),
                                    lastDate: DateTime(2100),
                                  );
                                  if (picked != null) {
                                    setState(() => _start = picked);
                                    await _load();
                                  }
                                },
                                icon: const Icon(Icons.calendar_today_rounded, size: 16),
                                label: Text('From ${_iso(_start)}'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: _end,
                                    firstDate: DateTime(2015),
                                    lastDate: DateTime(2100),
                                  );
                                  if (picked != null) {
                                    setState(() => _end = picked);
                                    await _load();
                                  }
                                },
                                icon: const Icon(Icons.calendar_today_rounded, size: 16),
                                label: Text('To ${_iso(_end)}'),
                              ),
                              if (canRead)
                                FilledButton.icon(
                                  onPressed: _busy ? null : _download,
                                  icon: const Icon(Icons.download_rounded, size: 18),
                                  label: const Text('Download day book'),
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
                          const Text('What this range adds up to',
                              style: TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 28,
                            runSpacing: 12,
                            children: [
                              _Fact('Receipts', '${_summary['receipts'] ?? 0}'),
                              _Fact('Total', _money(_summary['total'])),
                              _Fact('Voided',
                                  '${_summary['voided'] ?? 0} · ${_money(_summary['voided_total'])}'),
                            ],
                          ),
                          if (byMode.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            const Text('By payment mode',
                                style: TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 6),
                            ...byMode.entries.map((entry) => Text(
                                  '${entry.key} · ${_money(entry.value)}',
                                  style: const TextStyle(fontSize: 12),
                                )),
                          ],
                          if (byDay.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            const Text('By day',
                                style: TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 6),
                            ...byDay.entries.map((entry) => Text(
                                  '${entry.key} · ${_money(entry.value)}',
                                  style: const TextStyle(fontSize: 12),
                                )),
                          ],
                          const SizedBox(height: 14),
                          Text(
                            'The day book is a CSV: date, voucher number, type, narration with the student, class and invoice, ledger, debit, credit, mode, reference and void reason. A voided receipt stays in the book, reversed, with the reason. It is not a Tally XML import file: that format belongs to a licensed product and guessing at it would mis-post silently.',
                            style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.white60 : Colors.black54),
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
                fontSize: 10,
                color: isDark ? Colors.white54 : Colors.black45)),
        Text(value,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
      ],
    );
  }
}
