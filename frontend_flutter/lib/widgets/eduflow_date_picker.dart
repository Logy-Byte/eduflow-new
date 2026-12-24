import 'package:eduflow_app/core/responsive_layout.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

/// The same date chooser for records, forms and attendance. No typing mode:
/// year/month selectors jump directly, and disabled dates enforce form bounds.
Future<DateTime?> showEduFlowDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  DatePickerMode? initialDatePickerMode,
  String? helpText,
}) {
  final first = DateUtils.dateOnly(firstDate),
      last = DateUtils.dateOnly(lastDate);
  final existing = DateUtils.dateOnly(initialDate);
  final initial = existing.isBefore(first)
      ? first
      : existing.isAfter(last)
          ? last
          : existing;
  final reduce = MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.accessibleNavigationOf(context);
  if (!EduFlowResponsive.usesCenteredModal(MediaQuery.sizeOf(context).width)) {
    return showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      sheetAnimationStyle: reduce ? AnimationStyle.noAnimation : null,
      builder: (_) => _DateChooser(
          initial: initial,
          first: first,
          last: last,
          heading: helpText ?? 'Choose a date',
          sheet: true),
    );
  }
  return showGeneralDialog<DateTime>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close date picker',
      barrierColor: Colors.black54,
      transitionDuration:
          reduce ? Duration.zero : const Duration(milliseconds: 220),
      pageBuilder: (ctx, anim, secondary) => _DateChooser(
          initial: initial,
          first: first,
          last: last,
          heading: helpText ?? 'Choose a date'),
      transitionBuilder: (_, anim, secondary, child) => FadeTransition(
          opacity: anim,
          child: ScaleTransition(
              scale: anim.drive(Tween(begin: .96, end: 1.0)
                  .chain(CurveTween(curve: Curves.easeOutCubic))),
              child: child)));
}

/// Consistent month label and accessible direct month/year/date affordance.
class EduFlowMonthPickerButton extends StatelessWidget {
  const EduFlowMonthPickerButton(
      {super.key, required this.month, required this.onPressed});
  final DateTime month;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => TextButton.icon(
      onPressed: onPressed,
      style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          minimumSize: const Size(44, 44)),
      icon: const EduFlowIcon(Icons.calendar_month_rounded, size: 18),
      label: Text(DateFormat.yMMMM().format(month),
          textAlign: TextAlign.center,
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(fontWeight: FontWeight.w700)));
}

class _DateChooser extends StatefulWidget {
  const _DateChooser(
      {required this.initial,
      required this.first,
      required this.last,
      required this.heading,
      this.sheet = false});
  final bool sheet;
  final DateTime initial, first, last;
  final String heading;
  @override
  State<_DateChooser> createState() => _DateChooserState();
}

class _DateChooserState extends State<_DateChooser> {
  late DateTime _selected = widget.initial;
  late DateTime _month = DateTime(_selected.year, _selected.month);
  bool _allowed(DateTime d) =>
      !d.isBefore(widget.first) && !d.isAfter(widget.last);
  bool _monthAllowed(DateTime d) =>
      !DateTime(d.year, d.month + 1, 0).isBefore(widget.first) &&
      !DateTime(d.year, d.month).isAfter(widget.last);
  void _selectMonth(DateTime date) {
    if (!_monthAllowed(date)) return;
    // Direct month/year jumps are a selection, not just a visible-page
    // change. Preserve the day where possible and constrain it to the bounds.
    final maxDay = DateUtils.getDaysInMonth(date.year, date.month);
    var selected =
        DateTime(date.year, date.month, _selected.day.clamp(1, maxDay));
    if (selected.isBefore(widget.first)) selected = widget.first;
    if (selected.isAfter(widget.last)) selected = widget.last;
    setState(() {
      _month = DateTime(date.year, date.month);
      _selected = selected;
    });
  }

  Future<void> _chooseYear() async {
    final year = await showDialog<int>(
      context: context,
      builder: (_) => _YearGridDialog(
        firstYear: widget.first.year,
        lastYear: widget.last.year,
        selectedYear: _month.year,
      ),
    );
    if (!mounted || year == null) return;
    final minMonth = year == widget.first.year ? widget.first.month : 1;
    final maxMonth = year == widget.last.year ? widget.last.month : 12;
    _selectMonth(DateTime(year, _month.month.clamp(minMonth, maxMonth)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), cs = theme.colorScheme;
    final reduce = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final days = DateTime(_month.year, _month.month + 1, 0).day,
        offset = _month.weekday % 7;
    final content = ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 410),
        child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Expanded(
                        child: Text(widget.heading,
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800))),
                    IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.pop(context),
                        icon: const EduFlowIcon(Icons.close_rounded))
                  ]),
                  Text(DateFormat('EEE, d MMM y').format(_selected),
                      style: theme.textTheme.headlineSmall?.copyWith(
                          color: cs.primary, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                        flex: 3,
                        child: DropdownButtonFormField<int>(
                            key: ValueKey(
                                "month-${_month.year}-${_month.month}"),
                            value: _month.month,
                            isExpanded: true,
                            decoration: const InputDecoration(
                                labelText: 'Month', isDense: true),
                            items: [
                              for (int m = 1; m <= 12; m++)
                                if (_monthAllowed(DateTime(_month.year, m)))
                                  DropdownMenuItem(
                                      value: m,
                                      child: Text(
                                          DateFormat.MMMM()
                                              .format(DateTime(2024, m)),
                                          overflow: TextOverflow.ellipsis))
                            ],
                            onChanged: (m) {
                              if (m != null)
                                _selectMonth(DateTime(_month.year, m));
                            })),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: OutlinedButton(
                        key: const ValueKey('eduflow-year-select'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: _chooseYear,
                        child: Row(children: [
                          Expanded(
                              child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Year', style: theme.textTheme.labelSmall),
                              Text('${_month.year}',
                                  style: theme.textTheme.bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w700)),
                            ],
                          )),
                          const EduFlowIcon(Icons.expand_more_rounded,
                              size: 18),
                        ]),
                      ),
                    ),
                  ]),
                  Row(children: [
                    IconButton(
                        tooltip: 'Previous month',
                        onPressed: _monthAllowed(
                                DateTime(_month.year, _month.month - 1))
                            ? () => _selectMonth(
                                DateTime(_month.year, _month.month - 1))
                            : null,
                        icon: const EduFlowIcon(Icons.chevron_left_rounded,
                            size: 22)),
                    Expanded(
                        child: Text(DateFormat.yMMMM().format(_month),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.labelLarge)),
                    IconButton(
                        tooltip: 'Next month',
                        onPressed: _monthAllowed(
                                DateTime(_month.year, _month.month + 1))
                            ? () => _selectMonth(
                                DateTime(_month.year, _month.month + 1))
                            : null,
                        icon: const EduFlowIcon(Icons.chevron_right_rounded,
                            size: 22))
                  ]),
                  Row(children: [
                    for (final label in const [
                      'Su',
                      'Mo',
                      'Tu',
                      'We',
                      'Th',
                      'Fr',
                      'Sa'
                    ])
                      Expanded(
                          child: Center(
                              child: Text(label,
                                  style: theme.textTheme.labelSmall)))
                  ]),
                  for (int row = 0; row < (offset + days + 6) ~/ 7; row++)
                    Row(children: [
                      for (int col = 0; col < 7; col++)
                        Expanded(child: Builder(builder: (_) {
                          final n = row * 7 + col - offset + 1;
                          if (n < 1 || n > days)
                            return const SizedBox(height: 44);
                          final date = DateTime(_month.year, _month.month, n),
                              selected = DateUtils.isSameDay(
                                  DateTime(_month.year, _month.month, n),
                                  _selected);
                          final today =
                                  DateUtils.isSameDay(date, DateTime.now()),
                              enabled = _allowed(date);
                          return Semantics(
                              button: true,
                              selected: selected,
                              enabled: enabled,
                              label: DateFormat.yMMMd().format(date),
                              child: InkWell(
                                  onTap: enabled
                                      ? () => setState(() => _selected = date)
                                      : null,
                                  borderRadius: BorderRadius.circular(999),
                                  child: SizedBox(
                                      height: 44,
                                      child: Center(
                                          child: AnimatedContainer(
                                              duration: reduce
                                                  ? Duration.zero
                                                  : const Duration(
                                                      milliseconds: 150),
                                              height: 36,
                                              width: 36,
                                              decoration: BoxDecoration(
                                                  color: selected
                                                      ? cs.primary
                                                      : Colors.transparent,
                                                  shape: BoxShape.circle,
                                                  border: today && !selected
                                                      ? Border.all(
                                                          color: cs.primary)
                                                      : null),
                                              alignment: Alignment.center,
                                              child: Text('$n',
                                                  style: theme
                                                      .textTheme.bodyMedium
                                                      ?.copyWith(
                                                          color: selected
                                                              ? cs.onPrimary
                                                              : enabled
                                                                  ? cs.onSurface
                                                                  : cs.onSurface
                                                                      .withValues(
                                                                          alpha:
                                                                              .32),
                                                          fontWeight: selected
                                                              ? FontWeight.w800
                                                              : null)))))));
                        }))
                    ]),
                  const SizedBox(height: 12),
                  Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Cancel')),
                        FilledButton(
                            onPressed: () => Navigator.pop(context, _selected),
                            child: const Text('Choose date')),
                      ])
                ])));
    if (widget.sheet) {
      return Material(
        color: cs.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
            top: false,
            child: SizedBox(width: double.infinity, child: content)),
      );
    }
    return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        child: content);
  }
}

/// Every year permitted by the calling form is reachable, without inventing
/// out-of-range years or building hundreds of menu entries at once.
class _YearGridDialog extends StatefulWidget {
  const _YearGridDialog(
      {required this.firstYear,
      required this.lastYear,
      required this.selectedYear});
  final int firstYear, lastYear, selectedYear;
  @override
  State<_YearGridDialog> createState() => _YearGridDialogState();
}

class _YearGridDialogState extends State<_YearGridDialog> {
  static const _rowHeight = 50.0;
  late final ScrollController _scroll = ScrollController(
    initialScrollOffset:
        (((widget.selectedYear - widget.firstYear) ~/ 3) - 2).clamp(0, 10000) *
            _rowHeight,
  );
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final count = widget.lastYear - widget.firstYear + 1;
    final desired = ((count / 3).ceil() * _rowHeight + 76).clamp(160.0, 386.0);
    final height = desired.clamp(
        120.0, (MediaQuery.sizeOf(context).height - 40).clamp(120.0, 386.0));
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      insetPadding: const EdgeInsets.all(16),
      child: SizedBox(
        width: 360,
        height: height,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Column(children: [
            Row(children: [
              Expanded(
                  child: Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Choose year',
                              style: Theme.of(context).textTheme.titleMedium),
                          Text('${widget.firstYear}–${widget.lastYear}',
                              style: Theme.of(context).textTheme.labelSmall),
                        ],
                      ))),
              IconButton(
                  tooltip: 'Close year picker',
                  onPressed: () => Navigator.pop(context),
                  icon: const EduFlowIcon(Icons.close_rounded),
                  style: IconButton.styleFrom(shape: const CircleBorder())),
            ]),
            Expanded(
                child: Scrollbar(
              controller: _scroll,
              child: GridView.builder(
                key: const ValueKey('eduflow-year-grid'),
                controller: _scroll,
                padding: const EdgeInsets.only(top: 4, right: 8),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisExtent: _rowHeight,
                  crossAxisSpacing: 4,
                ),
                itemCount: count,
                itemBuilder: (_, index) {
                  final year = widget.firstYear + index;
                  final selected = year == widget.selectedYear;
                  return Padding(
                    padding: const EdgeInsets.all(3),
                    child: Semantics(
                      selected: selected,
                      child: TextButton(
                        key: ValueKey('eduflow-year-$year'),
                        style: TextButton.styleFrom(
                          shape: const StadiumBorder(),
                          foregroundColor:
                              selected ? cs.onPrimary : cs.onSurface,
                          backgroundColor: selected ? cs.primary : null,
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: () => Navigator.pop(context, year),
                        child: Text('$year'),
                      ),
                    ),
                  );
                },
              ),
            )),
          ]),
        ),
      ),
    );
  }
}
