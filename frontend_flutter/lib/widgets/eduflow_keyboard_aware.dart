import 'dart:async';
import 'package:flutter/material.dart';

/// Keeps a focused input visible while the keyboard opens. A platform keyboard
/// dismissal must release the retained EditableText focus rather than trigger
/// another ensureVisible / input connection cycle. Web Chrome can report IME
/// changes as viewport resizes instead of bottom insets.
class EduFlowKeyboardAware extends StatefulWidget {
  const EduFlowKeyboardAware({super.key, required this.child});
  final Widget child;
  @override
  State<EduFlowKeyboardAware> createState() => _EduFlowKeyboardAwareState();
}

class _EduFlowKeyboardAwareState extends State<EduFlowKeyboardAware>
    with WidgetsBindingObserver {
  Timer? _settle;
  bool _queued = false;
  bool _active = true;
  bool _focusCheckQueued = false;
  bool _measureQueued = false;
  bool _dismissed = false;
  bool _hadInset = false;
  bool _resizedForKeyboard = false;
  double? _viewportWidth, _fullHeight;
  double _minHeight = double.infinity;
  FocusNode? _lastFocus;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_focusChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleMeasure();
  }

  FocusNode? _focusedInput() {
    if (!mounted || !_active || ModalRoute.isCurrentOf(context) == false)
      return null;
    final node = FocusManager.instance.primaryFocus;
    final focused = node?.context;
    if (focused == null || !focused.mounted) return null;
    if (focused.widget is! EditableText &&
        focused.findAncestorWidgetOfExactType<EditableText>() == null) {
      return null;
    }
    var inside = false;
    focused.visitAncestorElements((e) {
      if (identical(e, context)) {
        inside = true;
        return false;
      }
      return true;
    });
    return inside ? node : null;
  }

  void _focusChanged() {
    // FocusManager can notify during removal of the login/form tree. Wait for
    // route mounting and focus detachment to finish before reading ancestors.
    if (!_active || !mounted || _focusCheckQueued) return;
    _focusCheckQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusCheckQueued = false;
      if (!mounted || !_active) return;
      final focused = _focusedInput();
      if (focused != _lastFocus) {
        _lastFocus = focused;
        if (focused != null) _dismissed = false;
      }
      if (!_dismissed && focused != null) _queue();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _scheduleMeasure() {
    if (!mounted || !_active || _measureQueued) return;
    _measureQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureQueued = false;
      if (!mounted || !_active) return;
      _measure();
      if (_dismissed || _focusedInput() == null) return;
      _queue();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void deactivate() {
    _active = false;
    _settle?.cancel();
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _active = true;
    _scheduleMeasure();
  }

  void _measure() {
    final view = View.maybeOf(context);
    if (view == null) return;
    final dpr = view.devicePixelRatio;
    final size = view.physicalSize / dpr;
    final bottom = view.viewInsets.bottom / dpr;
    final focused = _focusedInput();
    final changedWidth =
        _viewportWidth != null && (size.width - _viewportWidth!).abs() > 24;
    if (changedWidth || _fullHeight == null) {
      // Resizing/rotating the window is not a keyboard dismissal.
      _viewportWidth = size.width;
      _fullHeight = size.height;
      _minHeight = size.height;
      _hadInset = bottom > 24;
      _resizedForKeyboard = false;
      return;
    }
    final previousHeight = _fullHeight!;
    if (focused != null && bottom <= 24 && previousHeight - size.height > 120) {
      _resizedForKeyboard = true;
      _minHeight = size.height < _minHeight ? size.height : _minHeight;
    }
    final insetClosed = _hadInset && bottom <= 4;
    final viewportRestored = _resizedForKeyboard &&
        bottom <= 4 &&
        size.height - _minHeight > 100 &&
        previousHeight - size.height < 85;
    if (insetClosed || viewportRestored) {
      _hadInset = false;
      _resizedForKeyboard = false;
      _minHeight = size.height;
      _fullHeight = size.height;
      _settle?.cancel();
      // Do this only for the active route's editable input, not a different
      // modal, and never reschedule scrolling for this dismissal.
      if (focused != null) {
        _dismissed = true;
        focused.unfocus();
      }
      return;
    }
    if (bottom > 24) _hadInset = true;
    if (bottom <= 4 && !_resizedForKeyboard && focused == null) {
      _fullHeight = size.height;
      _minHeight = size.height;
    } else if (size.height > previousHeight) {
      _fullHeight = size.height;
    }
  }

  @override
  void didChangeMetrics() {
    if (!mounted || !_active) return;
    // A metrics event can coincide with a navigation transition.
    _scheduleMeasure();
    _settle?.cancel();
    _settle = Timer(const Duration(milliseconds: 120), () {
      if (!_active || !mounted || _dismissed) return;
      if (_hadInset || _resizedForKeyboard) _queue();
    });
  }

  void _queue() {
    if (!mounted || !_active || _queued || _dismissed) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (!mounted || !_active || _dismissed) return;
      final focused = _focusedInput()?.context;
      if (focused == null || Scrollable.maybeOf(focused) == null) return;
      final reduce = MediaQuery.disableAnimationsOf(context) ||
          MediaQuery.accessibleNavigationOf(context);
      Scrollable.ensureVisible(focused,
          duration: reduce ? Duration.zero : const Duration(milliseconds: 100),
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          curve: Curves.easeOutCubic);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _settle?.cancel();
    FocusManager.instance.removeListener(_focusChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
