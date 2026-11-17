import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../state/auth_provider.dart';
import '../core/friendly_error.dart';
import '../widgets/invoice_form.dart';
import '../widgets/fee_structures.dart';

class FeesScreen extends StatefulWidget {
  const FeesScreen({super.key});

  @override
  State<FeesScreen> createState() => _FeesScreenState();
}

class _FeesScreenState extends State<FeesScreen> {
  List<dynamic> _invoices = [];
  Map<String, dynamic>? _summary;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadFees();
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
    final amountCtrl = TextEditingController(text: '${inv['total_amount'] - inv['paid_amount']}');
    String paymentMethod = 'upi';
    String? dialogError;
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: Text('Collect Fee Payment - ${inv['invoice_number']}'),
              content: SizedBox(
                width: 380,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (dialogError != null) ...[
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.error_outline, size: 18, color: Theme.of(context).colorScheme.error),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                dialogError!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.onErrorContainer,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    Text('Student: ${inv['student_name']} (Roll: ${inv['roll_number']})'),
                    const SizedBox(height: 12),
                    TextField(
                      controller: amountCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Payment Amount (INR) *'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: paymentMethod,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Payment Mode'),
                      items: const [
                        DropdownMenuItem(value: 'upi', child: Text('UPI / QR Code')),
                        DropdownMenuItem(value: 'cash', child: Text('Cash Counter')),
                        DropdownMenuItem(value: 'card', child: Text('Debit / Credit Card')),
                        DropdownMenuItem(value: 'netbanking', child: Text('Net Banking')),
                      ],
                      onChanged: (val) => setDialogState(() => paymentMethod = val ?? 'upi'),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: isSaving ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.primary),
                  onPressed: isSaving ? null : () async {
                    final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                    final due = (inv['total_amount'] as num) - (inv['paid_amount'] as num);
                    if (amt > due + 0.000001) {
                      setDialogState(() => dialogError = 'The amount still due is ₹$due. Enter that or less.');
                      return;
                    }
                    if (amt <= 0) {
                      setDialogState(() => dialogError = 'Enter an amount greater than zero.');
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
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Payment recorded & receipt issued!'), backgroundColor: Colors.green),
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
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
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
              classes: classes is List ? classes : [], categories: cats is List ? cats : []);
          if (body != null) await ApiService().post('/fees/structures', body);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  Future<void> _newInvoice() async {
    try {
      final students = await ApiService().get('/students');
      if (!mounted) return;
      final body = await showInvoiceForm(context, students: students is List ? students : []);
      if (body == null) return;
      await ApiService().post('/fees/invoices', body);
      _loadFees();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Invoice created.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canCollect = auth.hasPermission('fees.collect');
    final canManage = auth.hasPermission('fees.manage');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Fee Structures, Challans & Payments', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(tooltip: 'Fee structures', icon: const Icon(Icons.account_tree_outlined), onPressed: _feeStructures),
          if (canManage)
            IconButton(tooltip: 'New invoice', icon: const Icon(Icons.add_card), onPressed: _newInvoice),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // KPI Overview
                  if (_summary != null)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _summaryItem('Total Billed', '₹${_summary!['total_billed']}', Colors.black87),
                            _summaryItem('Collected', '₹${_summary!['total_collected']}', Colors.green.shade700),
                            _summaryItem('Pending Dues', '₹${_summary!['pending_amount']}', Colors.red.shade700),
                            _summaryItem('Collection %', '${_summary!['collection_rate_percent']}%', Theme.of(context).colorScheme.primary),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),

                  const Text('Student Fee Invoices', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),

                  // Invoices List
                  Expanded(
                    child: _invoices.isEmpty
                        ? const Center(child: Text('No fee invoices generated.'))
                        : ListView.separated(
                            itemCount: _invoices.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (context, i) {
                              final inv = _invoices[i];
                              final isPaid = inv['status'] == 'paid';
                              return Card(
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: isPaid ? Colors.green.shade50 : Colors.amber.shade50,
                                    child: Icon(
                                      isPaid ? Icons.check_circle_outline : Icons.receipt_outlined,
                                      color: isPaid ? Colors.green.shade700 : Colors.amber.shade800,
                                    ),
                                  ),
                                  title: Text('${inv['title']} • ${inv['invoice_number']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                                  subtitle: Text('Student: ${inv['student_name']} • Total: ₹${inv['total_amount']} • Paid: ₹${inv['paid_amount']}'),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: isPaid ? Colors.green.shade50 : Colors.amber.shade50,
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: Text(
                                          (inv['status'] ?? 'unpaid').toUpperCase(),
                                          style: TextStyle(
                                            color: isPaid ? Colors.green.shade800 : Colors.amber.shade900,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ),
                                      if (!isPaid && canCollect) ...[
                                        const SizedBox(width: 8),
                                        OutlinedButton(
                                          onPressed: () => _showCollectPaymentDialog(inv),
                                          child: const Text('Collect'),
                                        ),
                                      ],
                                    ],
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

  Widget _summaryItem(String label, String value, Color color) {
    return Column(
      children: [
        Text(label, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
        const SizedBox(height: 4),
        Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
      ],
    );
  }
}
