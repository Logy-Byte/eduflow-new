import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';

/// Add or edit a grade scale: its bands, its pass mark and the board it follows.
Future<Map<String, dynamic>?> showGradeScaleForm(BuildContext context,
    {Map<String, dynamic>? initial}) {
  return showEduFlowModal<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _ScaleForm(initial: initial),
  );
}

class _BandRow {
  final TextEditingController min;
  final TextEditingController max;
  final TextEditingController grade;
  final TextEditingController points;

  _BandRow({String min = '', String max = '', String grade = '', String points = ''})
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
  String? _error;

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
    return EduFlowFormSheet(
      title: editing ? 'Edit grade scale' : 'Add grade scale',
      subtitle: 'The bands a school grades against, and the pass mark',
      icon: Icons.workspace_premium_rounded,
      error: _error,
      body: Form(
        key: _key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Scale name',
                hintText: 'e.g. CBSE 2026',
                prefixIcon: Icon(Icons.badge_outlined, size: 20),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _board,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Board (optional)',
                      hintText: 'e.g. CBSE',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 140,
                  child: TextFormField(
                    controller: _pass,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Pass %',
                      hintText: '35',
                    ),
                    validator: (v) {
                      final n = num.tryParse((v ?? '').trim());
                      return (n == null || n < 0 || n > 100)
                          ? 'Enter 0 to 100'
                          : null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                const Expanded(
                  child: Text('Bands',
                      style: TextStyle(
                          fontSize: 13, fontWeight: FontWeight.bold)),
                ),
                TextButton.icon(
                  onPressed: () => setState(() => _bands.add(_BandRow())),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add band'),
                ),
              ],
            ),
            ..._bands.asMap().entries.map((entry) {
              final index = entry.key;
              final band = entry.value;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextFormField(
                        controller: band.min,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'From %', isDense: true),
                        validator: _percentValidator,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 3,
                      child: TextFormField(
                        controller: band.max,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'To %', isDense: true),
                        validator: _percentValidator,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 3,
                      child: TextFormField(
                        controller: band.grade,
                        decoration: const InputDecoration(
                            labelText: 'Grade', isDense: true),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Grade'
                            : null,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: band.points,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Points', isDense: true),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove band',
                      onPressed: _bands.length == 1
                          ? null
                          : () => setState(() {
                                _bands.removeAt(index).dispose();
                              }),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: () {
            if (!_key.currentState!.validate()) return;
            final bands = _bands
                .map((b) => {
                      'min_percent': num.parse(b.min.text.trim()).toDouble(),
                      'max_percent': num.parse(b.max.text.trim()).toDouble(),
                      'grade': b.grade.text.trim(),
                      if (b.points.text.trim().isNotEmpty)
                        'points': num.parse(b.points.text.trim()).toDouble(),
                    })
                .toList();
            // Check the bands here too, so the reason shows in the form rather
            // than as a toast after it closes.
            for (final band in bands) {
              if ((band['max_percent'] as double) <
                  (band['min_percent'] as double)) {
                setState(() => _error =
                    'Band ${band['grade']} ends before it starts.');
                return;
              }
            }
            Navigator.pop(context, {
              'name': _name.text.trim(),
              'board': _board.text.trim().isEmpty ? null : _board.text.trim(),
              'pass_percent': num.parse(_pass.text.trim()).toDouble(),
              'bands': bands,
            });
          },
          child: Text(editing ? 'Save' : 'Add scale'),
        ),
      ],
    );
  }

  String? _percentValidator(String? v) {
    final n = num.tryParse((v ?? '').trim());
    if (n == null || n < 0 || n > 100) return '0-100';
    return null;
  }
}
