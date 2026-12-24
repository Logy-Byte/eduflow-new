import 'package:eduflow_app/core/responsive_layout.dart';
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
      required this.onPageSizeChanged,
      this.scrollToStart = true});
  final int totalItems, page, pageSize;
  final bool scrollToStart;
  final ValueChanged<int> onPageChanged, onPageSizeChanged;
  @override
  State<EduFlowPaginator> createState() => _EduFlowPaginatorState();
}

class _EduFlowPaginatorState extends State<EduFlowPaginator> {
  int get _pages =>
      widget.totalItems == 0 ? 1 : (widget.totalItems / widget.pageSize).ceil();
  int get _page => widget.page.clamp(0, _pages - 1);
  void _toStart() {
    if (!widget.scrollToStart) return;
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
      desktopMaxWidth: 400,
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
      key: const ValueKey('pagination-bar'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: LayoutBuilder(builder: (context, constraints) {
        final wide = EduFlowResponsive.fitsInline(
            constraints.maxWidth, MediaQuery.textScalerOf(context).scale(14),
            minimumWidth: EduFlowResponsive.inlinePaginationBreakpoint);
        final range = Text('$start–$end of ${widget.totalItems}',
            key: const ValueKey('pagination-range'),
            style: Theme.of(context).textTheme.bodySmall);
        final size = Row(mainAxisSize: MainAxisSize.min, children: [
          const Text('Rows', style: TextStyle(fontSize: 12)),
          const SizedBox(width: 6),
          DropdownButton<int>(
            value: widget.pageSize,
            items: [
              for (final s in ({10, 20, 50, widget.pageSize}.toList()..sort()))
                DropdownMenuItem(value: s, child: Text('$s'))
            ],
            onChanged: (s) {
              if (s != null) _changeSize(s);
            },
          ),
        ]);
        final navigation = Wrap(
          key: const ValueKey('pagination-navigation'),
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton(
              tooltip: 'Previous page',
              onPressed: _page > 0 ? () => _changePage(_page - 1) : null,
              icon: const EduFlowIcon(Icons.chevron_left_rounded),
            ),
            Tooltip(
              message: 'Go to page',
              child: OutlinedButton(
                key: const ValueKey('pagination-open-jump'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(70, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: _openJump,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('Page ${_page + 1} / $_pages'),
                  if (wide)
                    const Padding(
                      padding: EdgeInsets.only(left: 4),
                      child: EduFlowIcon(Icons.expand_more_rounded, size: 16),
                    ),
                ]),
              ),
            ),
            IconButton(
              tooltip: 'Next page',
              onPressed:
                  _page < _pages - 1 ? () => _changePage(_page + 1) : null,
              icon: const EduFlowIcon(Icons.chevron_right_rounded),
            ),
          ],
        );
        if (!wide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [range, size],
              ),
              Align(alignment: Alignment.centerRight, child: navigation),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: range),
            size,
            const SizedBox(width: 12),
            navigation,
          ],
        );
      }),
    );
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
  final _focus = FocusNode(debugLabel: 'page-number');
  int? get _number => int.tryParse(_controller.text);
  bool get _valid =>
      _number != null && _number! >= 1 && _number! <= widget.total;
  void _close([int? page]) {
    // Numeric page input is not credential/autofill data. End this isolated
    // text-input session before popping so the browser doesn't retain a stale
    // native editor or reopen the mobile keyboard at the next route.
    _focus.unfocus(disposition: UnfocusDisposition.scope);
    TextInput.finishAutofillContext(shouldSave: false);
    Navigator.of(context).pop(page);
  }

  void _go() {
    if (_valid) _close(_number);
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EduFlowFormSheet(
        title: 'Go to page',
        icon: Icons.format_list_numbered_rounded,
        onClose: () => _close(),
        body: AutofillGroup(
            onDisposeAction: AutofillContextAction.cancel,
            child: TextField(
              key: const ValueKey('pagination-page-input'),
              autofocus: true,
              focusNode: _focus,
              autofillHints: null,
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
                  prefixIcon: const EduFlowIcon(
                      Icons.format_list_numbered_rounded,
                      size: 20)),
            )),
        actions: [
          TextButton(onPressed: () => _close(), child: const Text('Cancel')),
          FilledButton(onPressed: _valid ? _go : null, child: const Text('Go')),
        ],
      );
}
