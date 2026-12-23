import '../widgets/eduflow_paginator.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/read_only_record_page.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../state/auth_provider.dart';
import '../core/friendly_error.dart';
import '../widgets/invoice_form.dart';
import '../widgets/fee_structures.dart';
import '../core/constants.dart';
import '../widgets/eduflow_illustrations.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_form_sheet.dart';

class FeesScreen extends StatefulWidget {
  const FeesScreen({super.key});

  @override
  State<FeesScreen> createState() => _FeesScreenState();
}

class _FeesScreenState extends State<FeesScreen> {
  List<dynamic> _invoices = [];

  /// The earliest unpaid invoice, so the installment card shows a real date
  /// instead of a fixed one, and disappears when nothing is due.
  Map<String, dynamic>? get _nextUnpaidInvoice {
    final open = _invoices
        .whereType<Map>()
        .where((i) => (i['status'] ?? '').toString() != 'paid')
        .toList();
    if (open.isEmpty) return null;
    open.sort(
        (a, b) => '${a['due_date'] ?? ''}'.compareTo('${b['due_date'] ?? ''}'));
    return open.first.cast<String, dynamic>();
  }

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec'
  ];

  String _prettyDate(dynamic value) {
    final parsed = DateTime.tryParse('${value ?? ''}');
    if (parsed == null) return 'a date to be set';
    return '${parsed.day} ${_months[parsed.month - 1]} ${parsed.year}';
  }

  Map<String, dynamic>? _summary;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadFees();
    _checkOnlinePayment();
  }

  bool _onlinePaymentReady = false;
  bool _payingOnline = false;

  Future<void> _checkOnlinePayment() async {
    try {
      final raw = await ApiService().get('/payments/status');
      final status =
          raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
      final ready =
          status['enabled'] == true && status['keys_configured'] == true;
      if (mounted && ready != _onlinePaymentReady) {
        setState(() => _onlinePaymentReady = ready);
      }
    } catch (_) {
      if (mounted && _onlinePaymentReady)
        setState(() => _onlinePaymentReady = false);
    }
  }

  Future<void> _payOnline(Map<String, dynamic> inv) async {
    setState(() => _payingOnline = true);
    try {
      final order = await ApiService()
          .post('/payments/orders', {'invoice_id': inv['id']});
      if (!mounted) return;
      final orderId = order['order_id'] ?? order['id'] ?? '';
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Razorpay order created'),
          content: Text(
            'Order $orderId for invoice ${inv['invoice_number'] ?? inv['id']}. '
            'Complete the card payment in the Razorpay checkout; the payment is recorded here once Razorpay confirms it.',
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close')),
          ],
        ),
      );
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _payingOnline = false);
    }
  }

  Future<void> _loadFees() async {
    setState(() => _isLoading = true);
    try {
      final invRes = await ApiService().get('/fees/invoices');
      final sumRes = await ApiService().get('/fees/summary');
      setState(() {
        _invoices = invRes is List ? invRes : [];
        _summary = sumRes is Map<String, dynamic> ? sumRes : null;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  void _showCollectPaymentDialog(dynamic inv) {
    final due = (inv['total_amount'] as num) - (inv['paid_amount'] as num);
    final amountCtrl = TextEditingController(text: '$due');
    String paymentMethod = 'upi';
    String? dialogError;
    bool isSaving = false;

    showEduFlowModal(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return EduFlowFormSheet(
              title: 'Collect Fee Payment',
              subtitle:
                  'Invoice ${inv['invoice_number']} • ${inv['student_name']}',
              icon: Icons.payments_rounded,
              error: dialogError,
              body: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .primary
                          .withOpacity(0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Theme.of(context)
                            .colorScheme
                            .primary
                            .withOpacity(0.2),
                      ),
                    ),
                    child: Row(
                      children: [
                        EduFlowIcon(
                          Icons.person_outline_rounded,
                          size: 20,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${inv['student_name']}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              Text(
                                'Roll: ${inv['roll_number'] ?? 'N/A'} • Remaining Due: ₹$due',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withOpacity(0.65),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  FutureBuilder<Map<String, dynamic>>(
                    future: ApiService()
                        .get('/payments/status')
                        .then<Map<String, dynamic>>(
                          (v) => v is Map
                              ? Map<String, dynamic>.from(v)
                              : <String, dynamic>{},
                        )
                        .catchError((_) => <String, dynamic>{}),
                    builder: (context, snap) {
                      final st = snap.data;
                      if (st == null || st.isEmpty)
                        return const SizedBox.shrink();
                      final onlineOn = st['enabled'] == true;
                      final keysReady = st['keys_configured'] == true;
                      final message = !onlineOn
                          ? 'Online payment is off for this school. Payments are recorded here as usual.'
                          : (!keysReady
                              ? 'Online payment is switched on, but no Razorpay keys are saved yet, so card payment would fail at checkout.'
                              : 'Online payment is on. Card payments are handled by Razorpay.');
                      return Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest
                              .withOpacity(0.5),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            EduFlowIcon(
                              onlineOn
                                  ? Icons.credit_card_rounded
                                  : Icons.money_off_rounded,
                              size: 18,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withOpacity(0.7),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                message,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withOpacity(0.75),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  if (_onlinePaymentReady)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: OutlinedButton.icon(
                        onPressed: _payingOnline ? null : () => _payOnline(inv),
                        icon: const EduFlowIcon(Icons.credit_card_rounded,
                            size: 18),
                        label: Text(_payingOnline
                            ? 'Opening checkout...'
                            : 'Pay online'),
                      ),
                    ),
                  TextField(
                    controller: amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Payment Amount (INR) *',
                      prefixIcon:
                          EduFlowIcon(Icons.currency_rupee_rounded, size: 20),
                    ),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    value: paymentMethod,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Payment Mode',
                      prefixIcon: EduFlowIcon(
                          Icons.account_balance_wallet_outlined,
                          size: 20),
                    ),
                    items: const [
                      DropdownMenuItem(
                          value: 'upi', child: Text('UPI / QR Code')),
                      DropdownMenuItem(
                          value: 'cash', child: Text('Cash Counter')),
                      DropdownMenuItem(
                          value: 'card', child: Text('Debit / Credit Card')),
                      DropdownMenuItem(
                          value: 'netbanking', child: Text('Net Banking')),
                    ],
                    onChanged: (val) =>
                        setDialogState(() => paymentMethod = val ?? 'upi'),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          final amt =
                              double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                          final currentDue = (inv['total_amount'] as num) -
                              (inv['paid_amount'] as num);
                          if (amt > currentDue + 0.000001) {
                            setDialogState(() => dialogError =
                                'The amount still due is ₹$currentDue.');
                            return;
                          }
                          if (amt <= 0) {
                            setDialogState(() => dialogError =
                                'Enter an amount greater than zero.');
                            return;
                          }
                          setDialogState(() {
                            isSaving = true;
                            dialogError = null;
                          });
                          try {
                            await ApiService().post('/fees/payments', {
                              'invoice_id': inv['id'],
                              'amount': amt,
                              'payment_method': paymentMethod,
                            });
                            if (ctx.mounted) Navigator.pop(ctx);
                            _loadFees();
                            if (mounted) {
                              EduFlowToast.showSuccess(
                                context,
                                'Payment recorded successfully!',
                              );
                            }
                          } catch (e) {
                            setDialogState(() {
                              isSaving = false;
                              dialogError = friendlyError(e);
                            });
                          }
                        },
                  child: isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Record Payment'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _feeStructures() async {
    final canManage = context.read<AuthProvider>().hasPermission('fees.manage');
    try {
      while (mounted) {
        final structs = await ApiService().get('/fees/structures');
        if (!mounted) return;
        final act = await showFeeStructuresDialog(context,
            structures: structs is List ? structs : [], canManage: canManage);
        if (act == null || !mounted) return;
        if (act == FeeStructureAction.addCategory) {
          final body = await showFeeCategoryForm(context);
          if (body != null) await ApiService().post('/fees/categories', body);
        } else {
          final classes = await ApiService().get('/classes');
          final cats = await ApiService().get('/fees/categories');
          if (!mounted) return;
          final body = await showFeeStructureForm(context,
              classes: classes is List ? classes : [],
              categories: cats is List ? cats : []);
          if (body != null) await ApiService().post('/fees/structures', body);
        }
      }
    } catch (e) {
      if (mounted) {
        EduFlowToast.showError(context, friendlyError(e));
      }
    }
  }

  Future<void> _newInvoice() async {
    try {
      final students = await ApiService().get('/students');
      if (!mounted) return;
      final body = await showInvoiceForm(context,
          students: students is List ? students : []);
      if (body == null) return;
      await ApiService().post('/fees/invoices', body);
      _loadFees();
      if (mounted) {
        EduFlowToast.showSuccess(context, 'Invoice created.');
      }
    } catch (e) {
      if (mounted) {
        EduFlowToast.showError(context, friendlyError(e));
      }
    }
  }

  Widget _transactionCard(Map inv, bool canCollect) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final isPaid = inv['status'] == 'paid';
    final totalAmt = inv['total_amount'] ?? 0;
    final invoiceNumber = inv['invoice_number'] ?? inv['id'] ?? '—';
    final studentName = inv['student_name'] ?? 'Student';

    return EduFlowCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: (!isPaid && canCollect)
          ? () => _showCollectPaymentDialog(inv)
          : () => showReadOnlyRecord(context,
                  heading: 'Transaction details',
                  title: 'Invoice #$invoiceNumber',
                  icon: Icons.receipt_long_outlined,
                  fields: {
                    'Student': studentName,
                    'Amount': totalAmt,
                    'Status': inv['status'],
                    'Due date': inv['due_date']
                  }),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isPaid ? const Color(0xFFE8F8F0) : const Color(0xFFFFF7ED),
              shape: BoxShape.circle,
            ),
            child: EduFlowIcon(
              isPaid ? Icons.check_circle_rounded : Icons.schedule_rounded,
              color: isPaid ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
              size: 20,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isPaid ? 'Fee Payment' : 'Fee Due',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: isDark ? Colors.white : const Color(0xFF152238),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$studentName • #$invoiceNumber',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade500,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Text(
            '₹ $totalAmt',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF152238),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _viewAllTransactions(bool canCollect) async {
    await showEduFlowDataPage<void>(
        context: context,
        builder: (ctx) => _FeeTransactionsPage(
              invoices: _invoices.whereType<Map>().toList(),
              card: (invoice) => _transactionCard(invoice, canCollect),
            ));
    if (mounted) _loadFees();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canCollect = auth.hasPermission('fees.collect');
    final canManage = auth.hasPermission('fees.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final pendingAmount = _summary?['pending_amount'];

    return Scaffold(
      backgroundColor:
          isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Stack(
              children: [
                SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                      16, 14, 16, AppShell.floatingBarPadding(context, 24)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Total Due Card (Figma Violet Gradient with 3D Wallet)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 22),
                        decoration: BoxDecoration(
                          color: const Color(0xFF174EAF),
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF64748B)
                                  .withValues(alpha: 0.14),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Total Due',
                                    style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: 0.85),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    pendingAmount == null
                                        ? 'Unavailable'
                                        : '₹ $pendingAmount',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 26,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.5,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  InkWell(
                                    onTap: _feeStructures,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 6),
                                      decoration: BoxDecoration(
                                        color:
                                            Colors.white.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'View Details',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          SizedBox(width: 4),
                                          EduFlowIcon(
                                              Icons.arrow_forward_rounded,
                                              size: 12,
                                              color: Colors.white),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (MediaQuery.sizeOf(context).width >= 360)
                              const Wallet3DIllustration(size: 68),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),

                      // Recent Transactions Section Header
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                              child: Text(
                            'Recent Transactions',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF152238),
                            ),
                          )),
                          GestureDetector(
                            onTap: () => _viewAllTransactions(canCollect),
                            child: const Text(
                              'View All  ›',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF174EAF),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Invoices / Transactions List
                      if (_invoices.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Center(
                            child: Text('No recent fee transactions.',
                                style: TextStyle(color: Colors.grey.shade500)),
                          ),
                        )
                      else
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _invoices.length.clamp(0, 5),
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final inv = _invoices[i] as Map;
                            return _transactionCard(inv, canCollect);
                          },
                        ),

                      if (_nextUnpaidInvoice != null) ...[
                        const SizedBox(height: 12),
                        EduFlowCard(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE9F1FC),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const EduFlowIcon(
                                    Icons.calendar_month_rounded,
                                    color: Color(0xFF174EAF),
                                    size: 20),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Next Installment',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Due on ${_prettyDate(_nextUnpaidInvoice!['due_date'])}',
                                      style: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFF64748B)),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      EduFlowPillButton(
                        key: const ValueKey('fees-primary-action'),
                        label: canManage ? 'Generate Invoice' : 'Pay Fees',
                        icon: Icons.payment_rounded,
                        isFullWidth: true,
                        onPressed: () {
                          if (canManage) {
                            _newInvoice();
                          } else if (_invoices.isNotEmpty) {
                            _showCollectPaymentDialog(_invoices.first);
                          } else {
                            EduFlowToast.showInfo(
                                context, 'No pending fees found.');
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _FeeTransactionsPage extends StatefulWidget {
  const _FeeTransactionsPage({required this.invoices, required this.card});
  final List<Map> invoices;
  final Widget Function(Map) card;
  @override
  State<_FeeTransactionsPage> createState() => _FeeTransactionsPageState();
}

class _FeeTransactionsPageState extends State<_FeeTransactionsPage> {
  String _query = '';
  int _page = 0, _pageSize = 10;
  @override
  Widget build(BuildContext context) {
    final filter = _query.trim().toLowerCase();
    final rows = widget.invoices
        .where((r) => [r['student_name'], r['invoice_number'], r['status']]
            .any((v) => (v?.toString() ?? '').toLowerCase().contains(filter)))
        .toList();
    final page =
        _page.clamp(0, rows.isEmpty ? 0 : (rows.length - 1) ~/ _pageSize);
    final shown = rows.skip(page * _pageSize).take(_pageSize).toList();
    return EduFlowDataPage(
        title: const Text('Transactions'),
        body: Column(children: [
          RoundedExpandableSearch(
              initiallyExpanded: true,
              hintText: 'Search transactions…',
              onChanged: (value) => setState(() {
                    _query = value;
                    _page = 0;
                  })),
          const SizedBox(height: 12),
          if (rows.isEmpty)
            const Expanded(
                child: Center(child: Text('No matching transactions.')))
          else
            Expanded(
                child: ListView.separated(
              key: ValueKey((page, _pageSize)),
              itemCount: shown.length + (rows.length > 10 ? 1 : 0),
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) => i < shown.length
                  ? widget.card(shown[i])
                  : EduFlowPaginator(
                      totalItems: rows.length,
                      page: page,
                      pageSize: _pageSize,
                      onPageChanged: (p) => setState(() => _page = p),
                      onPageSizeChanged: (n) => setState(() {
                            _pageSize = n;
                            _page = 0;
                          })),
            )),
        ]));
  }
}
