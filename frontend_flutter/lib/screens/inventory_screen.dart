import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_scroll_fab.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';

/// Inventory: what the school owns, what is on the shelf, and who has the rest.
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  static const _tabs = ['Items', 'Issued out'];
  static const _statuses = ['in_store', 'in_use', 'damaged', 'disposed'];

  String _tab = 'Items';
  String _search = '';
  bool _lowStockOnly = false;
  bool _isLoading = true;
  List<dynamic> _items = [];
  List<dynamic> _issues = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        ApiService().get('/inventory/items', queryParams: {
          if (_search.trim().isNotEmpty) 'search': _search.trim(),
          if (_lowStockOnly) 'low_stock_only': true,
        }),
        ApiService().get('/inventory/issues'),
      ]);
      if (!mounted) return;
      setState(() {
        _items = results[0] is List ? results[0] as List : [];
        _issues = results[1] is List ? results[1] as List : [];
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

  Future<void> _saveItem({Map<String, dynamic>? existing}) async {
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _ItemDialog(existing: existing, statuses: _statuses),
    );
    if (values == null) return;
    try {
      if (existing == null) {
        await ApiService().post('/inventory/items', values);
        _toast('Item added');
      } else {
        await ApiService().put('/inventory/items/${existing['id']}', values);
        _toast('Item saved');
      }
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _issue(Map<String, dynamic> item) async {
    final available = (item['available'] as num?) ?? 0;
    if (available <= 0) {
      _toast('Nothing of this is on the shelf to hand out.');
      return;
    }
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _IssueDialog(item: item, available: available),
    );
    if (values == null) return;
    try {
      await ApiService().post('/inventory/items/${item['id']}/issue', values);
      _toast('Handed out');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _return(Map<String, dynamic> issue) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Mark it returned?'),
        content: Text(
            '${issue['quantity']} × ${issue['item_name'] ?? 'item'} comes back to the shelf.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Returned'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService().post('/inventory/issues/${issue['id']}/return', {});
      _toast('Back on the shelf');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _delete(Map<String, dynamic> item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Delete this item?'),
        content: Text(
            'Delete "${item['name']}"? It is refused while stock is still out on loan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService().delete('/inventory/items/${item['id']}');
      _toast('Item deleted');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  static String _num(dynamic value) {
    if (value is num) {
      return value == value.roundToDouble()
          ? value.toInt().toString()
          : value.toString();
    }
    return value?.toString() ?? '0';
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('students.manage') ||
        auth.hasPermission('settings.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'Inventory',
      subtitle: 'School assets, stock and item handouts',
      icon: Icons.inventory_2_rounded,
      onReload: _load,
      floatingActionButton: canManage && _tab == 'Items'
          ? EduFlowAdaptiveFab(
              onPressed: () => _saveItem(),
              icon: const Icon(Icons.add),
              label: const Text('Add item'),
            )
          : null,
      body: Padding(
        padding: const EdgeInsets.all(12),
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
            if (_tab == 'Items')
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: MediaQuery.sizeOf(context).width < 600
                        ? double.infinity
                        : 360,
                    child: TextField(
                      decoration: InputDecoration(
                        hintText: 'Search items...',
                        prefixIcon: const Icon(Icons.search),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10)),
                        isDense: true,
                      ),
                      onSubmitted: (v) {
                        _search = v;
                        _load();
                      },
                    ),
                  ),
                  FilterChip(
                    label: const Text('Low stock only'),
                    selected: _lowStockOnly,
                    onSelected: (v) {
                      setState(() => _lowStockOnly = v);
                      _load();
                    },
                  ),
                ],
              ),
            const SizedBox(height: 16),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _tab == 'Items'
                      ? _itemsList(canManage, isDark)
                      : _issuesList(isDark),
            ),
          ],
        ),
      ),
    );
  }

  Widget _itemsList(bool canManage, bool isDark) {
    if (_items.isEmpty) {
      return Center(
        child: Text(
          'Nothing in the store yet. Add what the school owns: furniture, lab equipment, sports gear, stationery.',
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 13, color: isDark ? Colors.white60 : Colors.black54),
        ),
      );
    }
    return ListView.separated(
      itemCount: _items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final item = _items[i] as Map<String, dynamic>;
        final low = item['low_stock'] == true;
        final available = item['available'] ?? 0;
        final unit = item['unit']?.toString() ?? 'unit';
        return EduFlowModuleCard(
          child: ListTile(
            leading: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: low
                    ? Colors.orange.withValues(alpha: 0.16)
                    : Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.inventory_2_outlined,
                  size: 20,
                  color: low
                      ? Colors.orange.shade800
                      : Theme.of(context).colorScheme.primary),
            ),
            title: Text(item['name']?.toString() ?? 'Item',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(
              [
                item['category']?.toString() ?? 'general',
                if (item['location'] != null) item['location'].toString(),
                '${_num(item['quantity'])} $unit owned',
                '${_num(available)} on the shelf',
              ].join(' · '),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (low)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('Low',
                        style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.orange.shade900)),
                  ),
                if (canManage)
                  PopupMenuButton<String>(
                    tooltip: 'Item actions',
                    padding: EdgeInsets.zero,
                    onSelected: (v) {
                      if (v == 'issue') _issue(item);
                      if (v == 'edit') _saveItem(existing: item);
                      if (v == 'delete') _delete(item);
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'issue', child: Text('Hand out')),
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _issuesList(bool isDark) {
    if (_issues.isEmpty) {
      return Center(
        child: Text(
          'Nothing is out on loan.',
          style: TextStyle(
              fontSize: 13, color: isDark ? Colors.white60 : Colors.black54),
        ),
      );
    }
    return ListView.separated(
      itemCount: _issues.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final issue = _issues[i] as Map<String, dynamic>;
        final when = issue['issued_at']?.toString().split('T').first;
        final who = issue['issued_to_name']?.toString() ??
            issue['issued_to_type']?.toString() ??
            'someone';
        return EduFlowModuleCard(
          child: ListTile(
            leading: const Icon(Icons.outbox_outlined),
            title: Text(
                '${_num(issue['quantity'])} × ${issue['item_name'] ?? 'item'}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('With $who${when == null ? '' : ' · $when'}'),
            trailing: TextButton(
              onPressed: () => _return(issue),
              child: const Text('Returned'),
            ),
          ),
        );
      },
    );
  }
}

class _ItemDialog extends StatefulWidget {
  final Map<String, dynamic>? existing;
  final List<String> statuses;

  const _ItemDialog({this.existing, required this.statuses});

  @override
  State<_ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends State<_ItemDialog> {
  final _key = GlobalKey<FormState>();
  late final _name =
      TextEditingController(text: widget.existing?['name']?.toString() ?? '');
  late final _category = TextEditingController(
      text: widget.existing?['category']?.toString() ?? 'general');
  late final _quantity = TextEditingController(
      text: widget.existing?['quantity']?.toString() ?? '0');
  late final _unit = TextEditingController(
      text: widget.existing?['unit']?.toString() ?? 'unit');
  late final _reorder = TextEditingController(
      text: widget.existing?['reorder_level']?.toString() ?? '0');
  late final _location = TextEditingController(
      text: widget.existing?['location']?.toString() ?? '');
  late final _cost = TextEditingController(
      text: widget.existing?['unit_cost']?.toString() ?? '');
  late final _supplier = TextEditingController(
      text: widget.existing?['supplier']?.toString() ?? '');
  late String _status = widget.existing?['status']?.toString() ?? 'in_store';

  @override
  void dispose() {
    for (final c in [
      _name,
      _category,
      _quantity,
      _unit,
      _reorder,
      _location,
      _cost,
      _supplier,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return AlertDialog(
      scrollable: true,
      title: Text(editing ? 'Edit item' : 'Add item'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _key,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(
                      labelText: 'Item', hintText: 'e.g. Chalk box'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Name the item' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _category,
                        decoration:
                            const InputDecoration(labelText: 'Category'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _location,
                        decoration: const InputDecoration(
                            labelText: 'Where it is kept'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _quantity,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Quantity owned'),
                        validator: (v) {
                          final n = num.tryParse((v ?? '').trim());
                          return (n == null || n < 0)
                              ? 'Enter a quantity of 0 or more'
                              : null;
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _unit,
                        decoration: const InputDecoration(
                            labelText: 'Unit', hintText: 'box, piece, set'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _reorder,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Warn below'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _cost,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Unit cost (₹, optional)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _supplier,
                        decoration: const InputDecoration(
                            labelText: 'Supplier (optional)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _status,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: widget.statuses
                      .map((s) => DropdownMenuItem(
                          value: s, child: Text(s.replaceAll('_', ' '))))
                      .toList(),
                  onChanged: (v) => setState(() => _status = v ?? 'in_store'),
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
            if (!_key.currentState!.validate()) return;
            final cost = _cost.text.trim();
            Navigator.pop(context, {
              'name': _name.text.trim(),
              'category': _category.text.trim().isEmpty
                  ? 'general'
                  : _category.text.trim(),
              'quantity': num.parse(_quantity.text.trim()).toDouble(),
              'unit': _unit.text.trim().isEmpty ? 'unit' : _unit.text.trim(),
              'reorder_level':
                  num.tryParse(_reorder.text.trim())?.toDouble() ?? 0,
              'status': _status,
              if (_location.text.trim().isNotEmpty)
                'location': _location.text.trim(),
              if (cost.isNotEmpty) 'unit_cost': num.parse(cost).toDouble(),
              if (_supplier.text.trim().isNotEmpty)
                'supplier': _supplier.text.trim(),
            });
          },
          child: Text(editing ? 'Save' : 'Add item'),
        ),
      ],
    );
  }
}

class _IssueDialog extends StatefulWidget {
  final Map<String, dynamic> item;
  final num available;

  const _IssueDialog({required this.item, required this.available});

  @override
  State<_IssueDialog> createState() => _IssueDialogState();
}

class _IssueDialogState extends State<_IssueDialog> {
  final _key = GlobalKey<FormState>();
  final _quantity = TextEditingController(text: '1');
  final _name = TextEditingController();
  final _notes = TextEditingController();
  String _type = 'staff';

  @override
  void dispose() {
    _quantity.dispose();
    _name.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final unit = widget.item['unit']?.toString() ?? 'unit';
    return AlertDialog(
      scrollable: true,
      title: Text('Hand out ${widget.item['name'] ?? 'item'}'),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${widget.available} $unit on the shelf',
                  style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 12),
              TextFormField(
                controller: _quantity,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: 'How many ($unit)'),
                validator: (v) {
                  final n = num.tryParse((v ?? '').trim());
                  if (n == null || n <= 0) return 'Enter how many';
                  if (n > widget.available) {
                    return 'Only ${widget.available} on the shelf';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _type,
                decoration: const InputDecoration(labelText: 'To whom'),
                items: const [
                  DropdownMenuItem(value: 'staff', child: Text('Staff')),
                  DropdownMenuItem(value: 'student', child: Text('Student')),
                  DropdownMenuItem(
                      value: 'department', child: Text('Department')),
                  DropdownMenuItem(value: 'class', child: Text('Class')),
                ],
                onChanged: (v) => setState(() => _type = v ?? 'staff'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(
                    labelText: 'Their name', hintText: 'e.g. Ramesh, or Lab 2'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Say who is taking it'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notes,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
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
            if (!_key.currentState!.validate()) return;
            Navigator.pop(context, {
              'quantity': num.parse(_quantity.text.trim()).toDouble(),
              'issued_to_type': _type,
              'issued_to_name': _name.text.trim(),
              if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
            });
          },
          child: const Text('Hand out'),
        ),
      ],
    );
  }
}
