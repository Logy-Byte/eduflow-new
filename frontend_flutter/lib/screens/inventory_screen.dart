import '../widgets/eduflow_record_title.dart';
import '../widgets/eduflow_edit_guard.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/student_form_controls.dart';
import '../widgets/service_directory_controls.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/module_directory_row.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_scroll_fab.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';

/// Server status is authoritative. Missing status is supported for legacy
/// active-issue responses, but an explicit return date always closes the loan.
bool inventoryIssueIsActive(Map<dynamic, dynamic> issue) {
  final status = issue['status']?.toString().trim().toLowerCase();
  final returned = issue['returned_at'] ?? issue['return_date'];
  return (returned == null || '$returned'.trim().isEmpty) &&
      (status == null ||
          status.isEmpty ||
          status == 'issued' ||
          status == 'outstanding' ||
          status == 'active');
}

bool inventoryIsLowStock(Map<dynamic, dynamic> item) {
  final count = num.tryParse('${item['available']}');
  final threshold = num.tryParse('${item['reorder_level']}');
  return count != null && threshold != null
      ? count < threshold
      : item['low_stock'] == true;
}

String inventoryStockStatus(Map<dynamic, dynamic> item) {
  final status = item['status']?.toString().trim().toLowerCase();
  return switch (status) {
    'in_store' => 'In store',
    'in_use' => 'In use',
    'damaged' => 'Damaged',
    'disposed' => 'Disposed',
    null || '' => 'Not recorded',
    _ => status.replaceAll('_', ' '),
  };
}

String inventoryQuantityText(dynamic amount, String unit) {
  final number = num.tryParse('$amount');
  final text = number == null
      ? '0'
      : (number == number.roundToDouble() ? number.toInt() : number).toString();
  final singular = unit.trim().isEmpty ? 'unit' : unit.trim();
  // Preserve school-defined measurement units. Pluralize common count units only.
  const plurals = {
    'unit': 'units',
    'piece': 'pieces',
    'box': 'boxes',
    'set': 'sets',
    'book': 'books',
    'pack': 'packs',
    'bottle': 'bottles',
    'kit': 'kits',
    'bag': 'bags'
  };
  final label = number == 1
      ? plurals.entries
              .where((e) => e.value == singular)
              .map((e) => e.key)
              .firstOrNull ??
          singular
      : plurals[singular] ?? singular;
  return '$text $label';
}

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
  String _issueSearch = '';
  bool _lowStockOnly = false;
  bool _isLoading = true;
  int _generation = 0;
  List<dynamic> _items = [];
  List<dynamic> _issues = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        ApiService().get('/inventory/items', queryParams: {
          if (_search.trim().isNotEmpty) 'search': _search.trim(),
          if (_lowStockOnly) 'low_stock_only': true,
        }),
        ApiService().get('/inventory/issues'),
      ]);
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = results[0] is List ? results[0] as List : [];
        _issues = results[1] is List ? results[1] as List : [];
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() => _isLoading = false);
      _toast(friendlyError(e));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  Future<bool> _saveItem({Map<String, dynamic>? existing}) async {
    if (!_canManage) return false;
    final values = await showEduFlowForm<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _ItemDialog(existing: existing, statuses: _statuses),
    );
    if (values == null || !mounted || !_canManage) return false;
    try {
      if (existing == null) {
        await ApiService().post('/inventory/items', values);
        _toast('Item added');
      } else {
        await ApiService().put('/inventory/items/${existing['id']}', values);
        _toast('Item saved');
      }
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<bool> _issue(Map<String, dynamic> item) async {
    if (!_canManage) return false;
    final available = (item['available'] as num?) ?? 0;
    if (available <= 0) {
      _toast('Nothing of this is on the shelf to hand out.');
      return false;
    }
    final values = await showEduFlowForm<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _IssueDialog(item: item, available: available),
    );
    if (values == null || !mounted || !_canManage) return false;
    try {
      await ApiService().post('/inventory/items/${item['id']}/issue', values);
      _toast('Handed out');
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<bool> _return(Map<String, dynamic> issue) async {
    if (!inventoryIssueIsActive(issue) || !_canManage) return false;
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
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const EduFlowIcon(Icons.check_circle_outline),
            label: const Text('Mark returned'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || !_canManage) return false;
    try {
      await ApiService().post('/inventory/issues/${issue['id']}/return', {});
      _toast('Back on the shelf');
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<bool> _delete(Map<String, dynamic> item) async {
    if (!_canManage) return false;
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
            child: const Row(mainAxisSize: MainAxisSize.min, children: [
              EduFlowIcon(Icons.delete_outline, size: 18),
              SizedBox(width: 8),
              Text('Delete')
            ]),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || !_canManage) return false;
    try {
      await ApiService().delete('/inventory/items/${item['id']}');
      _toast('Item deleted');
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  bool get _canManage {
    final auth = context.read<AuthProvider>();
    return auth.hasPermission('students.manage') ||
        auth.hasPermission('settings.manage');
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
      refreshEnabled: !_isLoading,
      onReload: _load,
      floatingActionButton: canManage && _tab == 'Items'
          ? EduFlowAdaptiveFab(
              onPressed: () => _saveItem(),
              icon: const EduFlowIcon(Icons.add),
              label: const Text('Add item'),
            )
          : null,
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ServiceDirectorySearch(
              key: ValueKey(_tab),
              hint: _tab == 'Items' ? 'Search items…' : 'Search issued items…',
              onChanged: (v) {
                setState(() {
                  if (_tab == 'Items')
                    _search = v;
                  else
                    _issueSearch = v;
                });
                if (_tab == 'Items' && v.isEmpty) _load();
              },
              onSubmitted: (v) {
                if (_tab == 'Items') {
                  _search = v;
                  _load();
                }
              },
            ),
            const SizedBox(height: 10),
            EduFlowFilterTabs<String>(
              items: _tabs,
              selectedItem: _tab,
              labelBuilder: (t) => t,
              onSelected: (t) {
                if (_tab == t) return;
                setState(() {
                  _tab = t;
                  _search = '';
                  _issueSearch = '';
                });
                if (t == 'Items') _load();
              },
            ),
            if (_tab == 'Items') ...[
              const SizedBox(height: 10),
              EduFlowFilterMenu<bool>(
                items: const [false, true],
                selectedItem: _lowStockOnly,
                labelBuilder: (v) => v ? 'Low stock only' : 'All stock',
                prefix: 'Stock',
                onSelected: (v) {
                  setState(() => _lowStockOnly = v);
                  _load();
                },
              ),
            ],
            const SizedBox(height: 16),
            Expanded(
              child: _isLoading
                  ? const Center(child: EduFlowLoadingIndicator())
                  : _tab == 'Items'
                      ? _itemsList(canManage, isDark)
                      : _issuesList(canManage, isDark),
            ),
          ],
        ),
      ),
    );
  }

  Widget _itemsList(bool canManage, bool isDark) {
    final rows = filterServiceDirectory(
            _items, _search, ['name', 'category', 'location', 'unit'])
        .where(
            (row) => row is Map && (!_lowStockOnly || inventoryIsLowStock(row)))
        .toList();
    if (rows.isEmpty) {
      return ServiceDirectoryEmpty(
          icon: Icons.inventory_2_outlined,
          title: _lowStockOnly
              ? 'No low-stock items'
              : _search.trim().isEmpty
                  ? 'No inventory items'
                  : 'No matching items',
          message: 'Add and track the school’s stock here.');
    }
    return EduFlowPagedModuleList(
      key: const ValueKey('inventory-items'),
      resetKey: '$_search:$_lowStockOnly',
      totalItems: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final item = rows[i] as Map<String, dynamic>;
        final low = inventoryIsLowStock(item);
        final available = item['available'] ?? 0;
        final unit = item['unit']?.toString() ?? 'unit';
        return EduFlowModuleCard(
          child: ServiceRecordTile(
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
              child: EduFlowIcon(Icons.inventory_2_outlined,
                  size: 20,
                  color: low
                      ? (isDark
                          ? Colors.orange.shade300
                          : Colors.orange.shade800)
                      : Theme.of(context).colorScheme.primary),
            ),
            title: EduFlowRecordTitle(
                title: item['name']?.toString() ?? 'Item',
                tag: item['id'] == null ? null : 'inventory-item-${item['id']}',
                style: const TextStyle(fontWeight: FontWeight.bold),
                maxLines: 2),
            dense: true,
            subtitle: Text(
                '${inventoryQuantityText(available, unit)} available${low ? ' · Low stock' : ''}'),
            onTap: () async {
              final action = await showReadOnlyRecord(context,
                  heading: 'Inventory item',
                  titleHeroTag: item['id'] == null
                      ? null
                      : 'inventory-item-${item['id']}',
                  metricLabel: 'Available',
                  title: item['name']?.toString() ?? 'Item',
                  icon: Icons.inventory_2_outlined,
                  fields: {
                    'Category': item['category'],
                    'Location': item['location'],
                    'Owned': inventoryQuantityText(item['quantity'], unit),
                    'Available': inventoryQuantityText(available, unit),
                    'Status': inventoryStockStatus(item),
                    'Low stock': low ? 'Yes' : 'No'
                  },
                  canEdit: canManage,
                  canDelete: canManage,
                  onEdit: canManage ? () => _saveItem(existing: item) : null,
                  onDelete: canManage ? () => _delete(item) : null,
                  actions: [
                    if (canManage && (num.tryParse('$available') ?? 0) > 0)
                      ModuleDirectoryAction(
                          Icons.outbox_outlined, 'Hand out', () => _issue(item),
                          runFromDetail: () => _issue(item)),
                  ]);
              if (!mounted) return;
              if (action == RecordPageAction.edit)
                await _saveItem(existing: item);
              if (action == RecordPageAction.delete) await _delete(item);
            },
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (canManage)
                  PopupMenuButton<String>(
                    icon: const EduFlowIcon(Icons.more_vert_rounded),
                    tooltip: 'Item actions',
                    padding: EdgeInsets.zero,
                    onSelected: (v) {
                      if (v == 'issue') _issue(item);
                      if (v == 'edit') _saveItem(existing: item);
                      if (v == 'delete') _delete(item);
                    },
                    itemBuilder: (_) => [
                      if ((num.tryParse('$available') ?? 0) > 0)
                        const PopupMenuItem(
                            value: 'issue',
                            child: EduFlowActionLabel(
                                icon: Icons.outbox_outlined,
                                label: 'Hand out')),
                      PopupMenuItem(
                          value: 'edit',
                          child: EduFlowActionLabel(
                              icon: Icons.edit_outlined, label: 'Edit')),
                      PopupMenuItem(
                          value: 'delete',
                          child: EduFlowActionLabel(
                              icon: Icons.delete_outline, label: 'Delete')),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _issuesList(bool canManage, bool isDark) {
    final rows = filterServiceDirectory(_issues, _issueSearch, [
      'item_name',
      'issued_to_name',
      'issued_to_type',
      'issued_at'
    ]).where((row) => row is Map && inventoryIssueIsActive(row)).toList();
    if (rows.isEmpty) {
      return Center(
        child: Text(
          _issueSearch.trim().isEmpty
              ? 'Nothing is out on loan.'
              : 'No matching issues',
          style: TextStyle(
              fontSize: 13, color: isDark ? Colors.white60 : Colors.black54),
        ),
      );
    }
    return EduFlowPagedModuleList(
      key: const ValueKey('inventory-issues'),
      resetKey: _issueSearch,
      totalItems: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final issue = rows[i] as Map<String, dynamic>;
        final when = issue['issued_at']?.toString().split('T').first;
        final who = issue['issued_to_name']?.toString() ??
            issue['issued_to_type']?.toString() ??
            'someone';
        return EduFlowModuleCard(
          child: ServiceRecordTile(
            leading: const EduFlowIcon(Icons.outbox_outlined),
            title: EduFlowRecordTitle(
                title:
                    '${_num(issue['quantity'])} × ${issue['item_name'] ?? 'item'}',
                tag: issue['id'] == null
                    ? null
                    : 'inventory-issue-${issue['id']}',
                style: const TextStyle(fontWeight: FontWeight.bold),
                maxLines: 2),
            dense: true,
            subtitle: Text('With $who'),
            onTap: () => showReadOnlyRecord(context,
                heading: 'Issued item',
                titleHeroTag: issue['id'] == null
                    ? null
                    : 'inventory-issue-${issue['id']}',
                metricLabel: 'Quantity',
                title: issue['item_name']?.toString() ?? 'Item',
                icon: Icons.outbox_outlined,
                fields: {
                  'Quantity': issue['quantity'],
                  'Recipient': who,
                  'Issued on': when,
                  'Status': 'Issued out'
                },
                actions: [
                  if (canManage)
                    ModuleDirectoryAction(Icons.check_circle_outline,
                        'Mark returned', () => _return(issue),
                        runFromDetail: () => _return(issue)),
                ]),
            trailing: canManage
                ? PopupMenuButton<String>(
                    tooltip: 'Issue actions',
                    icon: const EduFlowIcon(Icons.more_vert_rounded),
                    onSelected: (_) => _return(issue),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                          value: 'return',
                          child: EduFlowActionLabel(
                              icon: Icons.check_circle_outline,
                              label: 'Mark returned')),
                    ],
                  )
                : null,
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

  bool get _dirty => {
        'name': _name.text,
        'category': _category.text,
        'quantity': _quantity.text,
        'unit': _unit.text,
        'reorder_level': _reorder.text,
        'location': _location.text,
        'unit_cost': _cost.text,
        'supplier': _supplier.text,
        'status': _status
      }.entries.any((entry) =>
          entry.value !=
          (widget.existing?[entry.key]?.toString() ??
              const {
                'category': 'general',
                'quantity': '0',
                'unit': 'unit',
                'reorder_level': '0',
                'status': 'in_store'
              }[entry.key] ??
              ''));
  bool get _valid {
    final n = num.tryParse(_quantity.text.trim());
    final reorder = num.tryParse(_reorder.text.trim());
    final cost = num.tryParse(_cost.text.trim());
    final owned = num.tryParse('${widget.existing?['quantity']}');
    final available = num.tryParse('${widget.existing?['available']}');
    final outstanding =
        owned != null && available != null ? owned - available : 0;
    return _name.text.trim().isNotEmpty &&
        n != null &&
        n.isFinite &&
        n >= 0 &&
        n >= outstanding &&
        (_reorder.text.trim().isEmpty ||
            (reorder != null && reorder.isFinite && reorder >= 0)) &&
        (_cost.text.trim().isEmpty ||
            (cost != null && cost.isFinite && cost >= 0));
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return EduFlowDirtyGuard(
        dirty: _dirty,
        child: EduFlowFormSheet(
          title: editing ? 'Edit item' : 'Add item',
          icon: Icons.inventory_2_outlined,
          body: SizedBox(
            width: double.infinity,
            child: Form(
              key: _key,
              onChanged: () => setState(() {}),
              autovalidateMode: AutovalidateMode.onUnfocus,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: _name,
                    decoration: const InputDecoration(
                        label: StudentFormLabel('Item', required: true),
                        hintText: 'e.g. Chalk box'),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Name the item'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  _InventoryFields(
                    children: [
                      TextFormField(
                        controller: _category,
                        decoration:
                            const InputDecoration(labelText: 'Category'),
                      ),
                      TextFormField(
                        controller: _location,
                        decoration: const InputDecoration(
                            labelText: 'Where it is kept'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _InventoryFields(
                    children: [
                      TextFormField(
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        controller: _quantity,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            label: StudentFormLabel('Quantity owned',
                                required: true)),
                        validator: (v) {
                          final n = num.tryParse((v ?? '').trim());
                          final owned =
                              num.tryParse('${widget.existing?['quantity']}');
                          final available =
                              num.tryParse('${widget.existing?['available']}');
                          final min = owned != null && available != null
                              ? owned - available
                              : 0;
                          if (n == null || !n.isFinite || n < 0)
                            return 'Enter a quantity of 0 or more';
                          if (n < min) return 'At least $min currently issued';
                          return null;
                        },
                      ),
                      TextFormField(
                        controller: _unit,
                        decoration: const InputDecoration(
                            labelText: 'Unit', hintText: 'box, piece, set'),
                      ),
                      TextFormField(
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        controller: _reorder,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Low-stock threshold'),
                        validator: (v) {
                          if ((v ?? '').trim().isEmpty) return null;
                          final n = num.tryParse(v!.trim());
                          return n == null || !n.isFinite || n < 0
                              ? 'Enter 0 or more'
                              : null;
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _InventoryFields(
                    children: [
                      TextFormField(
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        controller: _cost,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Unit cost (₹, optional)'),
                        validator: (v) {
                          final text = (v ?? '').trim();
                          if (text.isEmpty) return null;
                          final n = num.tryParse(text);
                          return n == null || !n.isFinite || n < 0
                              ? 'Enter a valid unit cost'
                              : null;
                        },
                      ),
                      TextFormField(
                        controller: _supplier,
                        decoration: const InputDecoration(
                            labelText: 'Supplier (optional)'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  EduFlowSearchSelect<String>(
                    value: _status,
                    isExpanded: true,
                    decoration: const InputDecoration(
                        label: StudentFormLabel('Status', required: true)),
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
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              icon: EduFlowIcon(
                  editing ? Icons.save_outlined : Icons.add_rounded),
              onPressed: !_valid
                  ? null
                  : () {
                      if (!_key.currentState!.validate()) return;
                      final cost = _cost.text.trim();
                      Navigator.pop(context, {
                        'name': _name.text.trim(),
                        'category': _category.text.trim().isEmpty
                            ? 'general'
                            : _category.text.trim(),
                        'quantity': num.parse(_quantity.text.trim()).toDouble(),
                        'unit': _unit.text.trim().isEmpty
                            ? 'unit'
                            : _unit.text.trim(),
                        'reorder_level':
                            num.tryParse(_reorder.text.trim())?.toDouble() ?? 0,
                        'status': _status,
                        if (_location.text.trim().isNotEmpty)
                          'location': _location.text.trim(),
                        if (cost.isNotEmpty)
                          'unit_cost': num.parse(cost).toDouble(),
                        if (_supplier.text.trim().isNotEmpty)
                          'supplier': _supplier.text.trim(),
                      });
                    },
              label: Text(editing ? 'Save' : 'Add item'),
            ),
          ],
        ));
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
    final qty = num.tryParse(_quantity.text.trim());
    final valid = qty != null &&
        qty.isFinite &&
        qty > 0 &&
        qty <= widget.available &&
        _name.text.trim().isNotEmpty;
    return EduFlowDirtyGuard(
        dirty: _quantity.text != '1' ||
            _name.text.isNotEmpty ||
            _notes.text.isNotEmpty ||
            _type != 'staff',
        child: EduFlowFormSheet(
          title: 'Hand out ${widget.item['name'] ?? 'item'}',
          icon: Icons.outbox_outlined,
          body: SizedBox(
            width: double.infinity,
            child: Form(
              key: _key,
              onChanged: () => setState(() {}),
              autovalidateMode: AutovalidateMode.onUnfocus,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      '${inventoryQuantityText(widget.available, unit)} on the shelf',
                      style: const TextStyle(fontSize: 12)),
                  const SizedBox(height: 12),
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: _quantity,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                        label: StudentFormLabel('How many ($unit)',
                            required: true)),
                    validator: (v) {
                      final n = num.tryParse((v ?? '').trim());
                      if (n == null || !n.isFinite || n <= 0)
                        return 'Enter how many';
                      if (n > widget.available) {
                        return 'Only ${widget.available} on the shelf';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  EduFlowSearchSelect<String>(
                    value: _type,
                    decoration: const InputDecoration(
                        label: StudentFormLabel('To whom', required: true)),
                    items: const [
                      DropdownMenuItem(value: 'staff', child: Text('Staff')),
                      DropdownMenuItem(
                          value: 'student', child: Text('Student')),
                      DropdownMenuItem(
                          value: 'department', child: Text('Department')),
                      DropdownMenuItem(value: 'class', child: Text('Class')),
                    ],
                    onChanged: (v) => setState(() => _type = v ?? 'staff'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: _name,
                    decoration: const InputDecoration(
                        label: StudentFormLabel('Their name', required: true),
                        hintText: 'e.g. Ramesh, or Lab 2'),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Say who is taking it'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _notes,
                    decoration:
                        const InputDecoration(labelText: 'Note (optional)'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              icon: const EduFlowIcon(Icons.outbox_outlined),
              onPressed: !valid
                  ? null
                  : () {
                      if (!_key.currentState!.validate()) return;
                      Navigator.pop(context, {
                        'quantity': num.parse(_quantity.text.trim()).toDouble(),
                        'issued_to_type': _type,
                        'issued_to_name': _name.text.trim(),
                        if (_notes.text.trim().isNotEmpty)
                          'notes': _notes.text.trim(),
                      });
                    },
              label: const Text('Hand out'),
            ),
          ],
        ));
  }
}

/// A local field group that stacks below a usable field label width.
class _InventoryFields extends StatelessWidget {
  final List<Widget> children;
  const _InventoryFields({required this.children});
  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        const gap = 12.0;
        final each = (constraints.maxWidth - gap * (children.length - 1)) /
            children.length;
        final stacked = each < 180 * MediaQuery.textScalerOf(context).scale(1);
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final child in children)
            SizedBox(
                width: stacked ? constraints.maxWidth : each, child: child),
        ]);
      });
}
