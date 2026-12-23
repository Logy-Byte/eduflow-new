import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'eduflow_form_sheet.dart';

/// Local paging for an already loaded, filtered list. Page is zero based.
class EduFlowPaginator extends StatefulWidget {
  const EduFlowPaginator(
      {super.key,
      required this.totalItems,
      required this.page,
      required this.pageSize,
      required this.onPageChanged,
      required this.onPageSizeChanged});
  final int totalItems, page, pageSize;
  final ValueChanged<int> onPageChanged, onPageSizeChanged;
  @override
  State<EduFlowPaginator> createState() => _EduFlowPaginatorState();
}

class _EduFlowPaginatorState extends State<EduFlowPaginator> {
  int get _pages =>
      widget.totalItems == 0 ? 1 : (widget.totalItems / widget.pageSize).ceil();
  int get _page => widget.page.clamp(0, _pages - 1);
  void _toStart() {
    final scroll = Scrollable.maybeOf(context);
    if (scroll != null &&
        scroll.position.hasContentDimensions &&
        scroll.position.pixels != scroll.position.minScrollExtent) {
      scroll.position.jumpTo(scroll.position.minScrollExtent);
    }
  }

  void _changePage(int page) {
    _toStart();
    widget.onPageChanged(page);
  }

  void _changeSize(int size) {
    _toStart();
    widget.onPageSizeChanged(size);
  }

  Future<void> _openJump() async {
    final selected = await showEduFlowModal<int>(
      context: context,
      builder: (_) => _PageJumpDialog(current: _page + 1, total: _pages),
    );
    if (!mounted || selected == null) return;
    if (selected >= 1 && selected <= _pages) {
      _changePage(selected - 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final start = widget.totalItems == 0 ? 0 : _page * widget.pageSize + 1;
    final end = ((_page + 1) * widget.pageSize).clamp(0, widget.totalItems);
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Wrap(
          alignment: WrapAlignment.end,
          runAlignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Text('$start–$end of ${widget.totalItems}',
                style: Theme.of(context).textTheme.bodySmall),
            Row(mainAxisSize: MainAxisSize.min, children: [
              const Text('Rows', style: TextStyle(fontSize: 12)),
              const SizedBox(width: 6),
              DropdownButton<int>(
                  value: widget.pageSize,
                  items: [
                    for (final s
                        in ({10, 20, 50, widget.pageSize}.toList()..sort()))
                      DropdownMenuItem(value: s, child: Text('$s'))
                  ],
                  onChanged: (s) {
                    if (s != null) _changeSize(s);
                  }),
            ]),
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                IconButton(
                    tooltip: 'Previous page',
                    onPressed: _page > 0 ? () => _changePage(_page - 1) : null,
                    icon: const EduFlowIcon(Icons.chevron_left_rounded)),
                Tooltip(
                    message: 'Go to page',
                    child: OutlinedButton(
                      key: const ValueKey('pagination-open-jump'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(70, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: _openJump,
                      child: Text('Page ${_page + 1} / $_pages'),
                    )),
                IconButton(
                    tooltip: 'Next page',
                    onPressed: _page < _pages - 1
                        ? () => _changePage(_page + 1)
                        : null,
                    icon: const EduFlowIcon(Icons.chevron_right_rounded)),
              ],
            ),
          ],
        ));
  }
}

/// A top-aligned, inset-aware page chooser rather than a text field at the
/// very bottom of a long list. Dialog reacts to native/web keyboard metrics;
/// the scroll view keeps the field and actions reachable on short viewports.
class _PageJumpDialog extends StatefulWidget {
  const _PageJumpDialog({required this.current, required this.total});
  final int current, total;
  @override
  State<_PageJumpDialog> createState() => _PageJumpDialogState();
}

class _PageJumpDialogState extends State<_PageJumpDialog> {
  late final TextEditingController _controller = TextEditingController(
      text: '${widget.current}')
    ..selection =
        TextSelection(baseOffset: 0, extentOffset: '${widget.current}'.length);
  int? get _number => int.tryParse(_controller.text);
  bool get _valid =>
      _number != null && _number! >= 1 && _number! <= widget.total;
  void _go() {
    if (_valid) Navigator.of(context).pop(_number);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EduFlowFormSheet(
        title: 'Go to page',
        icon: Icons.format_list_numbered_rounded,
        onClose: () => Navigator.of(context).maybePop(),
        body: TextField(
          key: const ValueKey('pagination-page-input'),
          autofocus: true,
          controller: _controller,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textInputAction: TextInputAction.go,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _go(),
          decoration: InputDecoration(
              labelText: 'Page number',
              helperText: '1–${widget.total}',
              errorText: _controller.text.isNotEmpty && !_valid
                  ? 'Choose a page from 1 to ${widget.total}'
                  : null,
              prefixIcon: const EduFlowIcon(Icons.format_list_numbered_rounded,
                  size: 20)),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel')),
          FilledButton(onPressed: _valid ? _go : null, child: const Text('Go')),
        ],
      );
}
