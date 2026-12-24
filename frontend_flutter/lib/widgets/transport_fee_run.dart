import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import 'eduflow_pull_refresh.dart';
import 'service_directory_controls.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'eduflow_module_scaffold.dart';
import 'read_only_record_page.dart';
import 'package:flutter/material.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../widgets/eduflow_toast.dart';

/// The transport fee head: who would be billed for a month, then the run itself.
class TransportFeeRun extends StatefulWidget {
  final bool canRun;
  final String? searchQuery;

  const TransportFeeRun({super.key, required this.canRun, this.searchQuery});

  @override
  State<TransportFeeRun> createState() => _TransportFeeRunState();
}

class _TransportFeeRunState extends State<TransportFeeRun> {
  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  late int _year;
  late int _month;
  String _query = '';
  String get _effectiveQuery => widget.searchQuery ?? _query;
  int _generation = 0;
  bool _isLoading = true;
  bool _isRunning = false;
  Map<String, dynamic>? _preview;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _year = now.year;
    _month = now.month;
    _load();
  }

  String get _monthKey => '$_year-${_month.toString().padLeft(2, '0')}';

  String get _monthLabel => '${_months[_month - 1]} $_year';

  void _step(int delta) {
    var month = _month + delta;
    var year = _year;
    if (month < 1) {
      month = 12;
      year -= 1;
    } else if (month > 12) {
      month = 1;
      year += 1;
    }
    setState(() {
      _month = month;
      _year = year;
    });
    _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final month = _monthKey;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final res = await ApiService()
          .get('/transport-billing/preview', queryParams: {'month': month});
      if (!mounted || generation != _generation) return;
      setState(() {
        _preview = res is Map<String, dynamic> ? res : null;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _isLoading = false;
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _run() async {
    final preview = _preview;
    if (preview == null || !widget.canRun || _isRunning || _isLoading) return;
    final month = _monthKey;
    final count = preview['to_bill'] ?? 0;
    final total = preview['total'] ?? 0;
    if ((int.tryParse('$count') ?? 0) <= 0) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text('Bill transport for $_monthLabel?'),
        content: Text(
            'This creates $count invoice(s) totalling ₹$total. Already billed riders are excluded from this preview. The server will validate this run.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Create $count invoice(s)'),
          ),
        ],
      ),
    );
    if (ok != true ||
        !mounted ||
        !widget.canRun ||
        _monthKey != month ||
        _isRunning ||
        _isLoading) return;
    setState(() => _isRunning = true);
    try {
      final res =
          await ApiService().post('/transport-billing/run', {'month': month});
      if (!mounted) return;
      final created = res is Map<String, dynamic> ? res['created'] ?? 0 : 0;
      final totalRun = res is Map<String, dynamic> ? res['total'] ?? 0 : 0;
      _toast('$created invoice(s) created, ₹$totalRun');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _isRunning = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  @override
  Widget build(BuildContext context) => EduFlowPullRefresh(
      onRefresh: _load, enabled: !_isLoading, child: _buildBody(context));

  Widget _buildBody(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Previous month',
              onPressed: _isRunning ? null : () => _step(-1),
              icon: const EduFlowIcon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Text(_monthLabel,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
            ),
            IconButton(
              tooltip: 'Next month',
              onPressed: _isRunning ? null : () => _step(1),
              icon: const EduFlowIcon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_isLoading)
          const Expanded(child: Center(child: EduFlowLoadingIndicator()))
        else if (_error != null)
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 13,
                            color: isDark ? Colors.white60 : Colors.black54)),
                    const SizedBox(height: 12),
                    OutlinedButton(
                        onPressed: _load, child: const Text('Try again')),
                  ],
                ),
              ),
            ),
          )
        else
          Expanded(child: _previewBody(_preview ?? const {})),
      ],
    );
  }

  Widget _previewBody(Map<String, dynamic> preview) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final allRows = preview['rows'] is List ? preview['rows'] as List : [];
    final rows = filterServiceDirectory(
        allRows, _effectiveQuery, ['student_name', 'route_name', 'stop_name']);
    final toBill = preview['to_bill'] ?? 0;
    final header = <Widget>[
      if (widget.searchQuery == null) ...[
        ServiceDirectorySearch(
            hint: 'Search transport fees…',
            onChanged: (v) => setState(() => _query = v)),
        const SizedBox(height: 12),
      ],
      Wrap(
        spacing: 28,
        runSpacing: 12,
        children: [
          _stat('Riders on a route', '${preview['riders'] ?? 0}'),
          _stat('To bill', '$toBill'),
          _stat('Total', '₹${preview['total'] ?? 0}'),
          _stat('Already billed', '${preview['already_billed'] ?? 0}'),
          _stat('No fee set', '${preview['zero_fee'] ?? 0}'),
        ],
      ),
      if (widget.canRun && toBill > 0)
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: _isRunning ? null : _run,
              icon: _isRunning
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const EduFlowIcon(Icons.receipt_long_rounded),
              label: Text(_isRunning ? 'Billing…' : 'Create invoices'),
            ),
            Text('One invoice per rider for $_monthLabel',
                style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white60 : Colors.black54)),
          ],
        ),
    ];
    if (rows.isEmpty) {
      return EduFlowModuleListView(
        children: [
          ...header,
          const SizedBox(height: 12),
          Text(
            _effectiveQuery.trim().isNotEmpty
                ? 'No matching riders.'
                : 'No student is on a bus yet, so there is nothing to bill for $_monthLabel.',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 13, color: isDark ? Colors.white60 : Colors.black54),
          ),
        ],
      );
    }
    return EduFlowPagedModuleList(
      header: header,
      resetKey: '$_monthKey:$_effectiveQuery',
      totalItems: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final row = rows[i] as Map<String, dynamic>;
        final billed = row['already_billed'] == true;
        final amount = (row['amount'] as num?) ?? 0;
        final stop = row['stop_name']?.toString();
        return EduFlowModuleCard(
          margin: EdgeInsets.zero,
          child: ServiceRecordTile(
            dense: true,
            leading: CircleAvatar(
              radius: 14,
              backgroundColor:
                  Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
              child: EduFlowIcon(Icons.person_outline_rounded,
                  size: 15, color: Theme.of(context).colorScheme.primary),
            ),
            title: Text(row['student_name']?.toString() ?? 'Student',
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            subtitle: Text(
              '${row['route_name'] ?? 'No route'}'
              '${stop == null ? '' : ' • $stop'}',
              style: const TextStyle(fontSize: 12),
            ),
            onTap: () => showReadOnlyRecord(context,
                heading: 'Transport fee',
                title: row['student_name']?.toString() ?? 'Student',
                icon: Icons.receipt_long_rounded,
                metricLabel: 'Amount',
                fields: {
                  'Month': _monthLabel,
                  'Route': row['route_name'],
                  'Stop': stop,
                  'Amount': '₹${_money(amount)}',
                  'Billing status': billed
                      ? 'Billed'
                      : amount > 0
                          ? 'Will bill'
                          : 'No fee'
                }),
            wideActions: true,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('₹${_money(amount)}',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.bold)),
                const SizedBox(width: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: billed
                        ? Colors.green.withValues(alpha: 0.12)
                        : amount > 0
                            ? Theme.of(context)
                                .colorScheme
                                .primary
                                .withValues(alpha: 0.10)
                            : (isDark ? Colors.white12 : Colors.black12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    billed
                        ? 'Billed'
                        : amount > 0
                            ? 'Will bill'
                            : 'No fee',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: billed
                          ? Colors.green.shade800
                          : amount > 0
                              ? Theme.of(context).colorScheme.primary
                              : (isDark ? Colors.white54 : Colors.black45),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static String _money(num value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toStringAsFixed(2);
  }

  Widget _stat(String label, String value) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(
                fontSize: 11,
                letterSpacing: 0.4,
                color: isDark ? Colors.white54 : Colors.black45)),
        const SizedBox(height: 2),
        Text(value,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      ],
    );
  }
}
