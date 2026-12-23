import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_scroll_fab.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/grade_scale_form.dart';

/// The grade scales a school grades against: bands, grade points and pass mark.
class GradeScalesScreen extends StatefulWidget {
  const GradeScalesScreen({super.key});

  @override
  State<GradeScalesScreen> createState() => _GradeScalesScreenState();
}

class _GradeScalesScreenState extends State<GradeScalesScreen> {
  bool _isLoading = true;
  List<dynamic> _scales = [];
  final _percent = TextEditingController();
  Map<String, dynamic>? _lookup;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _percent.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().get('/grade-scales');
      if (!mounted) return;
      setState(() {
        _scales = res is List ? res : [];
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

  Future<void> _save({Map<String, dynamic>? existing}) async {
    final values = await showGradeScaleForm(context, initial: existing);
    if (values == null) return;
    try {
      if (existing == null) {
        await ApiService().post('/grade-scales', values);
        _toast('Grade scale added');
      } else {
        await ApiService().put('/grade-scales/${existing['id']}', values);
        _toast('Grade scale saved');
      }
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _delete(Map<String, dynamic> scale) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Delete this scale?'),
        content: Text(
            'Delete "${scale['name']}"? Marks already graded keep their grade; the scale stops being available for new grading.'),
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
      await ApiService().delete('/grade-scales/${scale['id']}');
      _toast('Grade scale deleted');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _tryPercent() async {
    final value = num.tryParse(_percent.text.trim());
    if (value == null || value < 0 || value > 100) {
      _toast('Enter a percentage from 0 to 100');
      return;
    }
    try {
      final res = await ApiService().get('/grade-scales/default/grade',
          queryParams: {'percentage': value});
      if (!mounted) return;
      setState(() => _lookup = res is Map<String, dynamic> ? res : null);
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('exams.manage') ||
        auth.hasPermission('settings.manage') ||
        auth.hasPermission('students.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      title: 'Grade scales',
      subtitle: 'Grading bands and percentage lookup',
      icon: Icons.workspace_premium_outlined,
      onReload: _load,
      floatingActionButton: canManage
          ? EduFlowAdaptiveFab(
              onPressed: () => _save(),
              icon: const Icon(Icons.add),
              label: const Text('Add scale'),
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 160,
                        child: TextField(
                          controller: _percent,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Try a percentage',
                            isDense: true,
                            prefixIcon: Icon(Icons.percent_rounded, size: 18),
                          ),
                          onSubmitted: (_) => _tryPercent(),
                        ),
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton(
                          onPressed: _tryPercent,
                          child: const Text('Check grade')),
                      if (_lookup != null) ...[
                        const SizedBox(width: 16),
                        Text(
                          _lookup!['grade'] == null
                              ? 'No band covers ${_lookup!['percentage']}%'
                              : '${_lookup!['percentage']}% → ${_lookup!['grade']}'
                                  '${_lookup!['passed'] == true ? ' · pass' : ' · fail'}',
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 20),
                  Expanded(
                    child: _scales.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.workspace_premium_outlined,
                                      size: 44,
                                      color: isDark
                                          ? Colors.white38
                                          : Colors.black26),
                                  const SizedBox(height: 12),
                                  const Text('No grade scale yet',
                                      style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 6),
                                  Text(
                                    canManage
                                        ? 'Add the bands this school grades against: from what percentage, to what percentage, the grade, and its points.'
                                        : 'Once a scale is added it shows here with its bands.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        fontSize: 13,
                                        color: isDark
                                            ? Colors.white60
                                            : Colors.black54),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.separated(
                            itemCount: _scales.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, i) {
                              final scale = _scales[i] as Map<String, dynamic>;
                              final bands = scale['bands'] is List
                                  ? scale['bands'] as List
                                  : [];
                              return EduFlowModuleCard(
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                              scale['name']?.toString() ??
                                                  'Scale',
                                              style: const TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.bold)),
                                          if (scale['is_default'] == true) ...[
                                            const SizedBox(width: 8),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .primary
                                                    .withValues(alpha: 0.12),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: Text('Default',
                                                  style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .primary)),
                                            ),
                                          ],
                                          Text(
                                            'Pass ${scale['pass_percent']}%'
                                            '${scale['board'] == null ? '' : ' · ${scale['board']}'}',
                                            style: TextStyle(
                                                fontSize: 12,
                                                color: isDark
                                                    ? Colors.white54
                                                    : Colors.black45),
                                          ),
                                          if (canManage)
                                            PopupMenuButton<String>(
                                              tooltip: 'Scale actions',
                                              padding: EdgeInsets.zero,
                                              onSelected: (v) => v == 'edit'
                                                  ? _save(existing: scale)
                                                  : _delete(scale),
                                              itemBuilder: (_) => const [
                                                PopupMenuItem(
                                                    value: 'edit',
                                                    child: Text('Edit')),
                                                PopupMenuItem(
                                                    value: 'delete',
                                                    child: Text('Delete')),
                                              ],
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: bands.map((entry) {
                                          final band =
                                              entry as Map<String, dynamic>;
                                          final points = band['points'];
                                          return Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 10, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: isDark
                                                  ? Colors.white10
                                                  : Colors.black
                                                      .withValues(alpha: 0.05),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              '${band['grade']} · ${band['min_percent']}–${band['max_percent']}%'
                                              '${points == null ? '' : ' · $points pt'}',
                                              style:
                                                  const TextStyle(fontSize: 12),
                                            ),
                                          );
                                        }).toList(),
                                      ),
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
}
