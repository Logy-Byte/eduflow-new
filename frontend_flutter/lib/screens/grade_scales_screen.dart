import '../core/responsive_layout.dart';
import '../widgets/grade_band_form.dart';
import '../widgets/eduflow_ui_components.dart';
import 'dart:convert';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/service_directory_controls.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_paginator.dart';
import '../widgets/eduflow_scroll_fab.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../state/auth_provider.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/grade_scale_form.dart';
import '../widgets/module_directory_row.dart';
import '../widgets/read_only_record_page.dart';

/// The grade scales a school grades against: bands, grade points and pass mark.
class GradeScalesScreen extends StatefulWidget {
  const GradeScalesScreen({super.key});

  @override
  State<GradeScalesScreen> createState() => _GradeScalesScreenState();
}

class _GradeScalesScreenState extends State<GradeScalesScreen> {
  bool _isLoading = true;
  List<dynamic> _scales = [];
  String _query = '';
  int _page = 0, _pageSize = 20;
  List<dynamic> get _shown =>
      filterServiceDirectory(_scales, _query, ['name', 'description']);
  final _scroll = ScrollController();
  final _percent = TextEditingController();
  Map<String, dynamic>? _lookup;
  String? _percentageError;
  int _lookupGeneration = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _percent.dispose();
    _scroll.dispose();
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

  bool _mayManage() {
    final auth = context.read<AuthProvider>();
    return auth.hasPermission('exams.manage') ||
        auth.hasPermission('settings.manage') ||
        auth.hasPermission('students.manage');
  }

  bool _mayDeleteScale() {
    final auth = context.read<AuthProvider>();
    return auth.hasPermission('exams.manage') ||
        auth.hasPermission('settings.manage');
  }

  List<Map<String, dynamic>> _bands(Map scale) =>
      (scale['bands'] is List ? scale['bands'] as List : [])
          .whereType<Map>()
          .map((r) => Map<String, dynamic>.from(r))
          .toList();
  String _bandSignature(Map scale) => jsonEncode(_bands(scale)
      .map((b) => [b['grade'], b['min_percent'], b['max_percent'], b['points']])
      .toList());
  Future<bool> _changeBand(BuildContext detail, Map<String, dynamic> scale,
      {int? index, bool deleting = false}) async {
    if (!_mayManage() || scale['id'] == null) return false;
    final bands = _bands(scale);
    if (index != null && (index < 0 || index >= bands.length)) return false;
    if (deleting && bands.length <= 1) {
      _toast('Keep at least one band in every scale.');
      return false;
    }
    final initial = index == null ? null : bands[index];
    if (deleting) {
      final ok = await showDialog<bool>(
          context: detail,
          builder: (ctx) => AlertDialog(
                  title: const Text('Delete this band?'),
                  content: Text(
                      'Remove grade ${initial?['grade']} from "${scale['name']}"? The scale will no longer grade this percentage range unless another band covers it. Existing saved marks are not deleted.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel')),
                    FilledButton(
                        style: FilledButton.styleFrom(
                            backgroundColor: Theme.of(ctx).colorScheme.error,
                            foregroundColor: Theme.of(ctx).colorScheme.onError),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const EduFlowActionLabel(
                            icon: Icons.delete_outline, label: 'Delete band'))
                  ]));
      if (ok != true || !mounted || !_mayManage()) return false;
      bands.removeAt(index!);
    } else {
      final result =
          await showGradeBandForm(detail, initial: initial, otherBands: [
        for (var i = 0; i < bands.length; i++)
          if (i != index) bands[i]
      ]);
      if (result == null || !mounted || !_mayManage()) return false;
      if (index == null)
        bands.add(result);
      else
        bands[index] = result;
    }
    try {
      final current = await ApiService().get('/grade-scales');
      if (!mounted || !_mayManage()) return false;
      final latest = (current is List ? current : [])
          .whereType<Map>()
          .where((r) => r['id'] == scale['id'])
          .firstOrNull;
      if (latest == null || _bandSignature(latest) != _bandSignature(scale)) {
        _toast('This scale changed. Reopen it before editing bands.');
        return false;
      }
      await ApiService().put('/grade-scales/${scale['id']}', {
        'name': latest['name'],
        'board': latest['board'],
        'pass_percent': latest['pass_percent'],
        'is_default': latest['is_default'] == true,
        'bands': bands
      });
      if (mounted) {
        _toast(deleting ? 'Grade band deleted' : 'Grade band saved');
        await _load();
      }
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<bool> _save({Map<String, dynamic>? existing}) async {
    if (!_mayManage()) return false;
    final values = await showGradeScaleForm(context, initial: existing);
    if (values == null || !mounted || !_mayManage()) return false;
    try {
      if (existing == null) {
        await ApiService().post('/grade-scales', values);
        _toast('Grade scale added');
      } else {
        await ApiService().put('/grade-scales/${existing['id']}', values);
        _toast('Grade scale saved');
      }
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  Future<bool> _delete(Map<String, dynamic> scale) async {
    if (!_mayDeleteScale()) return false;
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
            child: const Row(mainAxisSize: MainAxisSize.min, children: [
              EduFlowIcon(Icons.delete_outline, size: 18),
              SizedBox(width: 8),
              Text('Delete')
            ]),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || !_mayDeleteScale()) return false;
    try {
      await ApiService().delete('/grade-scales/${scale['id']}');
      _toast('Grade scale deleted');
      await _load();
      return true;
    } catch (e) {
      _toast(friendlyError(e));
      return false;
    }
  }

  bool _validPercent(num? value) =>
      value != null && value.isFinite && value >= 0 && value <= 100;

  void _percentageChanged(String text) => setState(() {
        _lookupGeneration++;
        _lookup = null;
        _percentageError =
            text.trim().isEmpty || _validPercent(num.tryParse(text.trim()))
                ? null
                : 'Enter a percentage from 0 to 100';
      });

  Future<void> _tryPercent() async {
    final value = num.tryParse(_percent.text.trim());
    final generation = ++_lookupGeneration;
    setState(() {
      _lookup = null;
      _percentageError =
          _validPercent(value) ? null : 'Enter a percentage from 0 to 100';
    });
    if (!_validPercent(value)) return;
    try {
      final res = await ApiService().get('/grade-scales/default/grade',
          queryParams: {'percentage': value});
      if (!mounted || generation != _lookupGeneration) return;
      setState(() => _lookup = res is Map<String, dynamic> ? res : null);
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _openScaleDetails(Map<String, dynamic> scale, bool canManage,
      [Object? identity]) async {
    final bands = scale['bands'] is List
        ? (scale['bands'] as List).whereType<Map>()
        : const <Map>[];
    final bandDetails = bands.map((band) {
      final grade = band['grade'] ?? 'Grade not available';
      final minimum = band['min_percent'];
      final maximum = band['max_percent'];
      final points = band['points'];
      return '$grade · ${minimum ?? '—'}–${maximum ?? '—'}%'
          '${points == null ? '' : ' · $points pt'}';
    }).join('\n');
    final pass = scale['pass_percent'];
    final isDefault = scale['is_default'];
    await showReadOnlyRecord(
      context,
      heading: 'Grade scale details',
      titleHeroTag: identity,
      metricLabel: 'Pass mark',
      title: scale['name']?.toString() ?? 'Scale',
      icon: Icons.workspace_premium_outlined,
      supplementalBuilder: (ctx) =>
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Grade range', style: Theme.of(ctx).textTheme.titleMedium),
        for (final band in bands)
          LayoutBuilder(builder: (ctx, bounds) {
            final min = num.tryParse('${band['min_percent']}'),
                max = num.tryParse('${band['max_percent']}');
            if (min == null ||
                max == null ||
                !min.isFinite ||
                !max.isFinite ||
                min < 0 ||
                max > 100 ||
                min > max) return const SizedBox.shrink();
            final cs = Theme.of(ctx).colorScheme;
            return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${band['grade'] ?? 'Grade'}: $min–$max%'),
                      Container(
                          height: 8,
                          decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(4)),
                          child: Stack(children: [
                            Positioned(
                                left: bounds.maxWidth * min / 100,
                                width: bounds.maxWidth * (max - min) / 100,
                                height: 8,
                                child: DecoratedBox(
                                    decoration: BoxDecoration(
                                        color: cs.primary,
                                        borderRadius:
                                            BorderRadius.circular(4)))),
                          ])),
                    ]));
          }),
        if (canManage) ...[
          const SizedBox(height: 12),
          Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                  icon: const EduFlowIcon(Icons.add),
                  label: const Text('Add grade band'),
                  onPressed: () async {
                    final saved = await _changeBand(ctx, scale);
                    if (saved && ctx.mounted) Navigator.pop(ctx);
                  })),
        ],
        for (final (i, band) in _bands(scale).indexed)
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ModuleDirectoryRow(
                title: 'Grade ${band['grade'] ?? '—'}',
                caption:
                    '${band['min_percent']}–${band['max_percent']}% · ${band['points'] ?? '—'} points',
                icon: Icons.workspace_premium_outlined,
                menuTooltip: 'Band actions for ${band['grade']}',
                onOpenWithIdentity: (identity) async {
                  var changed = false;
                  await showReadOnlyRecord(ctx,
                      heading: 'Grade band',
                      title: 'Grade ${band['grade']}',
                      titleHeroTag: identity,
                      icon: Icons.workspace_premium_outlined,
                      fields: {
                        'From %': band['min_percent'],
                        'To %': band['max_percent'],
                        'Points': band['points']
                      },
                      canEdit: canManage,
                      canDelete: canManage && _bands(scale).length > 1,
                      onEdit: canManage
                          ? () async {
                              changed = await _changeBand(ctx, scale, index: i);
                              return changed;
                            }
                          : null,
                      onDelete: canManage && _bands(scale).length > 1
                          ? () async {
                              changed = await _changeBand(ctx, scale,
                                  index: i, deleting: true);
                              return changed;
                            }
                          : null);
                  if (changed && ctx.mounted) Navigator.pop(ctx);
                },
                actions: [
                  if (canManage)
                    ModuleDirectoryAction(Icons.edit_outlined, 'Edit band',
                        () async {
                      final saved = await _changeBand(ctx, scale, index: i);
                      if (saved && ctx.mounted) Navigator.pop(ctx);
                    }),
                  if (canManage && _bands(scale).length > 1)
                    ModuleDirectoryAction(Icons.delete_outline, 'Delete band',
                        () async {
                      final saved = await _changeBand(ctx, scale,
                          index: i, deleting: true);
                      if (saved && ctx.mounted) Navigator.pop(ctx);
                    }, destructive: true),
                ],
              )),
      ]),
      fields: {
        'Board': scale['board'],
        'Pass mark': pass == null ? null : '$pass%',
        'Default scale':
            isDefault == null ? null : (isDefault == true ? 'Yes' : 'No'),
        if (scale['description'] != null) 'Description': scale['description'],
        'Grading bands': bandDetails.isEmpty ? null : bandDetails,
      },
      canEdit: canManage,
      canDelete: canManage && _mayDeleteScale(),
      onEdit: canManage ? () => _save(existing: scale) : null,
      onDelete: canManage && _mayDeleteScale() ? () => _delete(scale) : null,
    );
  }

  Widget _percentageLookup(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final compact = constraints.maxWidth < 300 * textScale;
      final input = TextField(
        key: const ValueKey('grade-scale-percentage-input'),
        controller: _percent,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: 'Percentage',
          errorText: _percentageError,
          errorMaxLines: 2,
          prefixIcon: const EduFlowIcon(Icons.percent_rounded, size: 18),
        ),
        onChanged: _percentageChanged,
        onSubmitted: (_) => _tryPercent(),
      );
      final button = FilledButton(
        key: const ValueKey('grade-scale-check-button'),
        onPressed: _validPercent(num.tryParse(_percent.text.trim()))
            ? _tryPercent
            : null,
        style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
        child: const Row(mainAxisSize: MainAxisSize.min, children: [
          EduFlowIcon(Icons.check_circle_outline, size: 18),
          SizedBox(width: 8),
          Text('Check grade'),
        ]),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (compact) ...[
            input,
            const SizedBox(height: 8),
            button,
          ] else
            Row(
              children: [
                Expanded(child: input),
                const SizedBox(width: 8),
                button,
              ],
            ),
          if (_lookup != null) ...[
            const SizedBox(height: 10),
            Text(
              _lookup!['grade'] == null
                  ? 'No band covers ${_lookup!['percentage']}%'
                  : '${_lookup!['percentage']}% → ${_lookup!['grade']}'
                      '${_lookup!['passed'] == true ? ' · pass' : ' · fail'}',
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ],
      );
    });
  }

  Widget _scaleRow(Map<String, dynamic> scale, bool canManage) {
    final name = scale['name']?.toString() ?? 'Scale';
    final id = scale['id'];
    final canAct = canManage && id != null;
    return ModuleDirectoryRow(
      key: ValueKey('grade-scale-row-$id'),
      title: name,
      icon: Icons.workspace_premium_outlined,
      menuTooltip: 'Scale actions',
      onOpenWithIdentity: (identity) =>
          _openScaleDetails(scale, canAct, identity),
      actions: [
        if (canAct) ...[
          ModuleDirectoryAction(
              Icons.edit_outlined, 'Edit', () => _save(existing: scale)),
          if (_mayDeleteScale())
            ModuleDirectoryAction(
                Icons.delete_outline, 'Delete', () => _delete(scale),
                destructive: true),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('exams.manage') ||
        auth.hasPermission('settings.manage') ||
        auth.hasPermission('students.manage');
    final shown = _shown;
    final page = _page
        .clamp(0, shown.isEmpty ? 0 : (shown.length - 1) ~/ _pageSize)
        .toInt();
    final rows = shown.skip(page * _pageSize).take(_pageSize).toList();
    return EduFlowModuleScaffold(
      title: 'Grade scales',
      maxContentWidth: EduFlowResponsive.recordMaxWidth,
      subtitle: 'Grading bands and percentage lookup',
      icon: Icons.workspace_premium_outlined,
      onReload: _load,
      refreshEnabled: !_isLoading,
      floatingActionButton: canManage
          ? EduFlowAdaptiveFab(
              onPressed: () => _save(),
              icon: const EduFlowIcon(Icons.add),
              label: const Text('Add scale'),
            )
          : null,
      body: CustomScrollView(
        key: const ValueKey('grade-scale-directory-scroll'),
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ServiceDirectorySearch(
                    hint: 'Search grade scales…',
                    onChanged: (v) => setState(() {
                      _query = v;
                      _page = 0;
                    }),
                  ),
                  const SizedBox(height: 12),
                  _percentageLookup(context),
                ],
              ),
            ),
          ),
          if (_isLoading && _scales.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: EduFlowLoadingIndicator()),
              ),
            )
          else if (shown.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: ServiceDirectoryEmpty(
                icon: _query.trim().isNotEmpty
                    ? Icons.search
                    : Icons.workspace_premium_outlined,
                title: _query.trim().isNotEmpty
                    ? 'No matching records'
                    : 'No grade scale yet',
                message: _query.trim().isNotEmpty
                    ? 'Try a different search.'
                    : canManage
                        ? 'Add the bands this school grades against: from what percentage, to what percentage, the grade, and its points.'
                        : 'Once a scale is added, it will appear here.',
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              sliver: SliverList.separated(
                itemCount: rows.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (context, i) => _scaleRow(
                    Map<String, dynamic>.from(rows[i] as Map), canManage),
              ),
            ),
          if (shown.length > 10)
            SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                sliver: SliverToBoxAdapter(
                    child: EduFlowPaginator(
                  totalItems: shown.length,
                  page: page,
                  pageSize: _pageSize,
                  onPageChanged: (n) {
                    setState(() => _page = n);
                    if (_scroll.hasClients) _scroll.jumpTo(0);
                  },
                  onPageSizeChanged: (n) {
                    setState(() {
                      _pageSize = n;
                      _page = 0;
                    });
                    if (_scroll.hasClients) _scroll.jumpTo(0);
                  },
                ))),
          const EduFlowModuleScrollTail(),
        ],
      ),
    );
  }
}
