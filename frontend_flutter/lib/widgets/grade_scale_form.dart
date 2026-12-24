import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';
import 'student_form_controls.dart';

/// Add or edit a grade scale: its bands, its pass mark and the board it follows.
Future<Map<String, dynamic>?> showGradeScaleForm(BuildContext context,
    {Map<String, dynamic>? initial}) {
  return showEduFlowForm<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _ScaleForm(initial: initial),
  );
}

class _BandRow {
  final TextEditingController min;
  final TextEditingController max;
  final TextEditingController grade;
  final TextEditingController points;

  _BandRow(
      {String min = '', String max = '', String grade = '', String points = ''})
      : min = TextEditingController(text: min),
        max = TextEditingController(text: max),
        grade = TextEditingController(text: grade),
        points = TextEditingController(text: points);

  void dispose() {
    min.dispose();
    max.dispose();
    grade.dispose();
    points.dispose();
  }
}

class _ScaleForm extends StatefulWidget {
  final Map<String, dynamic>? initial;
  const _ScaleForm({this.initial});

  @override
  State<_ScaleForm> createState() => _ScaleFormState();
}

class _ScaleFormState extends State<_ScaleForm> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _name =
      TextEditingController(text: widget.initial?['name']?.toString() ?? '');
  late final TextEditingController _board =
      TextEditingController(text: widget.initial?['board']?.toString() ?? '');
  late final TextEditingController _pass = TextEditingController(
      text: widget.initial?['pass_percent']?.toString() ?? '35');
  late final List<_BandRow> _bands = _initialBands();
  bool _dirty = false;

  String? get _validationError {
    if (_name.text.trim().isEmpty ||
        _name.text.trim().length > 80 ||
        _board.text.trim().length > 60 ||
        _percentValidator(_pass.text) != null)
      return 'Enter a name and valid pass percentage.';
    if (_bands.isEmpty) return 'Add at least one grading band.';
    final ranges = <(num, num)>[];
    for (final b in _bands) {
      final min = num.tryParse(b.min.text.trim()),
          max = num.tryParse(b.max.text.trim());
      final points = num.tryParse(b.points.text.trim());
      if (_percentValidator(b.min.text) != null ||
          _percentValidator(b.max.text) != null ||
          max! < min! ||
          b.grade.text.trim().isEmpty ||
          b.grade.text.trim().length > 10 ||
          (b.points.text.trim().isNotEmpty &&
              (points == null || !points.isFinite))) {
        return 'Complete each grading band with a valid range and grade.';
      }
      ranges.add((min!, max!));
    }
    ranges.sort((a, b) => a.$1.compareTo(b.$1));
    for (var i = 1; i < ranges.length; i++) {
      if (ranges[i].$1 <= ranges[i - 1].$2)
        return 'Grading bands must not overlap.';
    }
    return null;
  }

  void _changed() => setState(() => _dirty = true);

  List<_BandRow> _initialBands() {
    final existing = widget.initial?['bands'];
    if (existing is List && existing.isNotEmpty) {
      return existing.map((b) {
        final band = b as Map<String, dynamic>;
        return _BandRow(
          min: _numText(band['min_percent']),
          max: _numText(band['max_percent']),
          grade: band['grade']?.toString() ?? '',
          points: band['points'] == null ? '' : _numText(band['points']),
        );
      }).toList();
    }
    return [
      _BandRow(min: '90', max: '100', grade: 'A1', points: '10'),
      _BandRow(min: '35', max: '89', grade: 'B1', points: '8'),
    ];
  }

  static String _numText(dynamic value) {
    if (value == null) return '';
    final n = value is num ? value : num.tryParse(value.toString());
    if (n == null) return '';
    return n == n.roundToDouble() ? n.toInt().toString() : n.toString();
  }

  @override
  void dispose() {
    _name.dispose();
    _board.dispose();
    _pass.dispose();
    for (final b in _bands) {
      b.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    return EduFlowDirtyGuard(
        dirty: _dirty,
        child: EduFlowFormSheet(
          title: editing ? 'Edit grade scale' : 'Add grade scale',
          subtitle: 'The bands a school grades against, and the pass mark',
          icon: Icons.workspace_premium_rounded,
          error: _dirty ? _validationError : null,
          onClose: () => Navigator.of(context).maybePop(),
          body: Form(
            key: _key,
            onChanged: _changed,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  key: const ValueKey('grade-scale-form-name'),
                  controller: _name,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Scale name', required: true),
                    errorMaxLines: 3,
                    hintText: 'e.g. CBSE 2026',
                    prefixIcon: EduFlowIcon(Icons.badge_outlined, size: 20),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
                ),
                const SizedBox(height: 14),
                LayoutBuilder(builder: (context, constraints) {
                  final textScale =
                      MediaQuery.textScalerOf(context).scale(14) / 14;
                  final compact = constraints.maxWidth < 300 * textScale;
                  final board = TextFormField(
                    key: const ValueKey('grade-scale-form-board'),
                    controller: _board,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Board (optional)',
                      hintText: 'e.g. CBSE',
                    ),
                  );
                  final pass = TextFormField(
                    key: const ValueKey('grade-scale-form-pass'),
                    controller: _pass,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      label: StudentFormLabel('Pass %', required: true),
                      hintText: '35',
                      errorMaxLines: 3,
                    ),
                    validator: (v) {
                      final n = num.tryParse((v ?? '').trim());
                      return (n == null || !n.isFinite || n < 0 || n > 100)
                          ? 'Enter 0 to 100'
                          : null;
                    },
                  );
                  if (compact) {
                    return Column(
                      children: [board, const SizedBox(height: 12), pass],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: board),
                      const SizedBox(width: 12),
                      Expanded(child: pass),
                    ],
                  );
                }),
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Expanded(
                      child: Text('Bands',
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.bold)),
                    ),
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _dirty = true;
                        _bands.add(_BandRow());
                      }),
                      icon: const EduFlowIcon(Icons.add, size: 18),
                      label: const Text('Add band'),
                    ),
                  ],
                ),
                ..._bands.asMap().entries.map((entry) {
                  final index = entry.key;
                  final band = entry.value;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: LayoutBuilder(builder: (context, constraints) {
                      final width = constraints.maxWidth;
                      final textScale =
                          MediaQuery.textScalerOf(context).scale(14) / 14;
                      final compact = width < 500 * textScale;
                      final fieldWidth = width < 190 * textScale
                          ? width
                          : compact
                              ? (width - 8) / 2
                              : (width - 24) / 4;
                      return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  SizedBox(
                                    width: fieldWidth,
                                    child: TextFormField(
                                      controller: band.min,
                                      autovalidateMode:
                                          AutovalidateMode.onUserInteraction,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                              decimal: true),
                                      decoration: const InputDecoration(
                                          label: StudentFormLabel('From %',
                                              required: true),
                                          isDense: true,
                                          errorMaxLines: 3),
                                      validator: _percentValidator,
                                    ),
                                  ),
                                  SizedBox(
                                    width: fieldWidth,
                                    child: TextFormField(
                                      controller: band.max,
                                      autovalidateMode:
                                          AutovalidateMode.onUserInteraction,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                              decimal: true),
                                      decoration: const InputDecoration(
                                          label: StudentFormLabel('To %',
                                              required: true),
                                          isDense: true,
                                          errorMaxLines: 3),
                                      validator: (value) {
                                        final error = _percentValidator(value);
                                        if (error != null) return error;
                                        final min =
                                            num.tryParse(band.min.text.trim());
                                        final max =
                                            num.tryParse((value ?? '').trim());
                                        if (min != null &&
                                            min.isFinite &&
                                            max != null &&
                                            max < min) {
                                          return 'Cannot be below From %';
                                        }
                                        return null;
                                      },
                                    ),
                                  ),
                                  SizedBox(
                                    width: fieldWidth,
                                    child: TextFormField(
                                      controller: band.grade,
                                      autovalidateMode:
                                          AutovalidateMode.onUserInteraction,
                                      decoration: const InputDecoration(
                                          label: StudentFormLabel('Grade',
                                              required: true),
                                          isDense: true,
                                          errorMaxLines: 3),
                                      validator: (v) =>
                                          (v == null || v.trim().isEmpty)
                                              ? 'Grade'
                                              : null,
                                    ),
                                  ),
                                  SizedBox(
                                    width: fieldWidth,
                                    child: TextFormField(
                                      controller: band.points,
                                      autovalidateMode:
                                          AutovalidateMode.onUserInteraction,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                              decimal: true, signed: true),
                                      decoration: const InputDecoration(
                                          labelText: 'Points',
                                          isDense: true,
                                          errorMaxLines: 3),
                                      validator: (value) {
                                        final raw = (value ?? '').trim();
                                        if (raw.isEmpty) return null;
                                        final points = num.tryParse(raw);
                                        return points == null ||
                                                !points.isFinite
                                            ? 'Enter a number'
                                            : null;
                                      },
                                    ),
                                  ),
                                ]),
                            Align(
                                alignment: Alignment.centerRight,
                                child: IconButton(
                                  tooltip: 'Remove band',
                                  onPressed: _bands.length == 1
                                      ? null
                                      : () => setState(() {
                                            _dirty = true;
                                            _bands.removeAt(index).dispose();
                                          }),
                                  icon: const EduFlowIcon(Icons.delete_outline,
                                      size: 18),
                                )),
                          ]);
                    }),
                  );
                }),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _validationError != null
                  ? null
                  : () {
                      if (!_key.currentState!.validate()) return;
                      final bands = _bands
                          .map((b) => {
                                'min_percent':
                                    num.parse(b.min.text.trim()).toDouble(),
                                'max_percent':
                                    num.parse(b.max.text.trim()).toDouble(),
                                'grade': b.grade.text.trim(),
                                if (b.points.text.trim().isNotEmpty)
                                  'points': num.parse(b.points.text.trim())
                                      .toDouble(),
                              })
                          .toList();
                      Navigator.pop(context, {
                        'name': _name.text.trim(),
                        'board': _board.text.trim().isEmpty
                            ? null
                            : _board.text.trim(),
                        'pass_percent': num.parse(_pass.text.trim()).toDouble(),
                        if (widget.initial != null)
                          'is_default': widget.initial?['is_default'] == true,
                        'bands': bands,
                      });
                    },
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const EduFlowIcon(Icons.save_outlined, size: 18),
                const SizedBox(width: 8),
                Flexible(child: Text(editing ? 'Save' : 'Add scale'))
              ]),
            ),
          ],
        ));
  }

  String? _percentValidator(String? v) {
    final n = num.tryParse((v ?? '').trim());
    if (n == null || !n.isFinite || n < 0 || n > 100) return '0-100';
    return null;
  }
}
