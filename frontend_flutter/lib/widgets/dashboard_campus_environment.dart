import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'dashboard_reference_scene.dart';

/// The welcome scene is intentionally display-only. Dashboard data and actions
/// stay in their existing sections beneath it.
class DashboardCampusEnvironment extends StatefulWidget {
  final String name;
  final String role;
  final DateTime? now;

  /// Optional logical scroll pixels. If omitted, uses the nearest scrollable.
  final ValueListenable<double>? scrollOffset;

  const DashboardCampusEnvironment({
    super.key,
    required this.name,
    required this.role,
    this.now,
    this.scrollOffset,
  });

  @override
  State<DashboardCampusEnvironment> createState() =>
      _DashboardCampusEnvironmentState();
}

enum _DayPhase { morning, afternoon, evening, night }

_DayPhase _phase(DateTime time) {
  if (time.hour >= 6 && time.hour < 12) return _DayPhase.morning;
  if (time.hour >= 12 && time.hour < 17) return _DayPhase.afternoon;
  if (time.hour >= 17 && time.hour < 20) return _DayPhase.evening;
  return _DayPhase.night;
}

String _greeting(_DayPhase p) => switch (p) {
      _DayPhase.morning => 'Good morning',
      _DayPhase.afternoon => 'Good afternoon',
      _DayPhase.evening || _DayPhase.night => 'Good evening',
    };

class _DashboardCampusEnvironmentState extends State<DashboardCampusEnvironment>
    with TickerProviderStateMixin {
  late final AnimationController _motion;
  late final AnimationController _textMotion;
  final ValueNotifier<double> _depth = ValueNotifier<double>(0);
  ScrollPosition? _scroll;
  ScrollableState? _scrollState;
  Size _windowSize = Size.zero;
  Timer? _clock;
  Timer? _nextCycle, _activationTimer;
  bool? _wasTabActive;
  bool _activationHold = false;
  late DateTime _time;
  bool _reduced = false;
  bool _tickerAllowed = true;
  bool _visible = true;
  bool get _scrolling => _scroll?.isScrollingNotifier.value ?? false;
  bool get _canAnimate =>
      _visible &&
      _tickerAllowed &&
      !_activationHold &&
      !_reduced &&
      !_scrolling;

  @override
  void initState() {
    super.initState();
    _time = widget.now ?? DateTime.now();
    widget.scrollOffset?.addListener(_onScroll);
    _motion =
        AnimationController(vsync: this, duration: const Duration(seconds: 12))
          ..addStatusListener(_onMotionStatus);
    _textMotion = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 650));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    // Pause scenery behind non-opaque overlays (blurred quick actions,
    // search, details sheets), so the backdrop remains cache-friendly.
    final tabActive = TickerMode.of(context);
    if (!tabActive) {
      _activationTimer?.cancel();
      _activationHold = false;
      // Greeting is a completed entrance when the retained page reopens.
      _textMotion.value = 1;
    } else if (_wasTabActive == false) {
      _activationHold = true;
      _activationTimer?.cancel();
      _activationTimer = Timer(const Duration(milliseconds: 320), () {
        if (!mounted) return;
        _activationHold = false;
        _onScroll();
      });
    }
    _wasTabActive = tabActive;
    _tickerAllowed = tabActive && (ModalRoute.isCurrentOf(context) ?? true);
    _scrollState = Scrollable.maybeOf(context);
    _windowSize = MediaQuery.sizeOf(context);
    final next = _scrollState?.position;
    if (next != _scroll) {
      _scroll?.removeListener(_onScroll);
      _scroll?.isScrollingNotifier.removeListener(_onScroll);
      _scroll = next;
      _scroll?.addListener(_onScroll);
      _scroll?.isScrollingNotifier.addListener(_onScroll);
    }
    if (_reduced) _textMotion.value = 1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onScroll();
    });
  }

  @override
  void didUpdateWidget(covariant DashboardCampusEnvironment oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.scrollOffset != oldWidget.scrollOffset) {
      oldWidget.scrollOffset?.removeListener(_onScroll);
      widget.scrollOffset?.addListener(_onScroll);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _onScroll();
      });
    }
    if (widget.now != oldWidget.now) {
      _time = widget.now ?? DateTime.now();
      _nextCycle?.cancel();
      _nextCycle = null;
      _motion.reset();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _sync();
      });
    }
  }

  void _onMotionStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !_canAnimate) return;
    // Short rests between complete scene cycles allow other frame work to
    // settle, with no animation timer while scrolled out of view.
    _nextCycle?.cancel();
    _nextCycle = Timer(const Duration(milliseconds: 800), () {
      _nextCycle = null;
      if (mounted && _canAnimate) _motion.forward(from: 0);
    });
  }

  void _onScroll() {
    if (!mounted) return;
    final render = context.findRenderObject();
    if (render is RenderBox && render.attached && render.hasSize) {
      final rect = render.localToGlobal(Offset.zero) & render.size;
      Rect viewport = Offset.zero & _windowSize;
      final scroller = _scrollState?.context.findRenderObject();
      if (scroller is RenderBox && scroller.attached && scroller.hasSize) {
        viewport = viewport
            .intersect(scroller.localToGlobal(Offset.zero) & scroller.size);
      }
      _visible = rect.overlaps(viewport);
    }
    final offset = widget.scrollOffset?.value ??
        (_scroll?.hasPixels == true ? _scroll!.pixels : 0.0);
    final nextDepth = _scrolling
        ? _depth.value
        : _canAnimate && offset.isFinite
            ? offset.clamp(0.0, 180.0).toDouble()
            : 0.0;
    if (_depth.value != nextDepth) _depth.value = nextDepth;
    _sync();
  }

  void _sync() {
    if (!mounted) return;
    if (_canAnimate) {
      if (!_motion.isAnimating && _nextCycle == null) {
        if (_motion.isCompleted) {
          _motion.forward(from: 0);
        } else {
          _motion.forward();
        }
      }
      if (!_textMotion.isAnimating && !_textMotion.isCompleted) {
        _textMotion.forward();
      }
    } else {
      _nextCycle?.cancel();
      _nextCycle = null;
      _motion.stop();
      _textMotion.stop();
      if (_scrolling) _textMotion.value = 1;
    }
    if (widget.now == null && _visible && _tickerAllowed) {
      _refreshTime();
      _clock ??=
          Timer.periodic(const Duration(minutes: 1), (_) => _refreshTime());
    } else {
      _clock?.cancel();
      _clock = null;
    }
  }

  void _refreshTime() {
    if (!mounted || !_visible || !_tickerAllowed || widget.now != null) return;
    final t = DateTime.now();
    if (_phase(t) == _phase(_time)) return;
    setState(() => _time = t);
    _nextCycle?.cancel();
    _nextCycle = null;
    if (_canAnimate) _motion.forward(from: 0);
  }

  Widget _entrance(int index, Widget child) {
    if (_reduced) return child;
    final start = index * .14;
    final animation = _textMotion.drive(CurveTween(
      curve:
          Interval(start, math.min(1, start + .52), curve: Curves.easeOutCubic),
    ));
    return FadeTransition(
      opacity: index < 2
          ? Tween<double>(begin: .88, end: 1).animate(animation)
          : animation,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, .16), end: Offset.zero)
            .animate(animation),
        child: child,
      ),
    );
  }

  @override
  void dispose() {
    _scroll?.removeListener(_onScroll);
    _scroll?.isScrollingNotifier.removeListener(_onScroll);
    widget.scrollOffset?.removeListener(_onScroll);
    _depth.dispose();
    _clock?.cancel();
    _nextCycle?.cancel();
    _activationTimer?.cancel();
    _motion.dispose();
    _textMotion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final time = widget.now ?? _time;
    final phase = _phase(time);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final night = phase == _DayPhase.night;
    final lightText = dark || night;
    final ink = lightText ? const Color(0xFFF4F8FF) : const Color(0xFF0C1B30);
    final muted = lightText ? const Color(0xFFCBD8E6) : const Color(0xFF34455C);
    final blue = lightText ? const Color(0xFF91C7FF) : const Color(0xFF0754DB);
    final haze = lightText ? const Color(0xFF152942) : const Color(0xFFF1F7FD);
    return LayoutBuilder(builder: (context, bounds) {
      final w = bounds.maxWidth.isFinite ? bounds.maxWidth : 640.0;
      final narrow = w < 700;
      final compact = w < 480;
      final inset =
          narrow ? (w < 360 ? 16.0 : 22.0) : (w * .074).clamp(38.0, 100.0);
      final contentWidth = narrow ? w - inset * 2 : math.min(w * .46, 650.0);
      final nameSize =
          narrow ? (compact ? 35.0 : 44.0) : (w * .057).clamp(40.0, 84.0);
      final welcomeSize =
          narrow ? (compact ? 25.0 : 30.0) : (w * .032).clamp(28.0, 48.0);
      final minHeight = compact
          ? (w < 360 ? 350.0 : 380.0)
          : narrow
              ? 410.0
              : (w * .33).clamp(395.0, 470.0);

      return ClipRect(
        child: Container(
          width: w,
          constraints: BoxConstraints(minHeight: minHeight),
          child: Stack(children: [
            Positioned.fill(
              child: ExcludeSemantics(
                  child: DashboardReferenceScene(
                dark: dark,
                now: time,
                motion: _motion,
                depth: _depth,
              )),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                    decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: narrow ? Alignment.topLeft : Alignment.centerLeft,
                    end: narrow ? Alignment.bottomRight : Alignment.centerRight,
                    colors: [
                      haze.withValues(alpha: narrow ? .88 : .42),
                      haze.withValues(alpha: narrow ? .65 : .22),
                      haze.withValues(alpha: 0),
                    ],
                    stops: narrow ? const [0, .26, .82] : const [0, .32, .65],
                  ),
                )),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                inset,
                narrow ? 24 : (w * .045).clamp(34.0, 75.0),
                inset,
                narrow ? 110 : 42,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: contentWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _entrance(
                        0,
                        Text(
                          _greeting(phase),
                          style: TextStyle(
                            fontSize: narrow ? 16 : 20,
                            color: ink,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -.2,
                          ),
                        )),
                    if (widget.name.trim().isNotEmpty) ...[
                      SizedBox(height: narrow ? 6 : 12),
                      _entrance(
                          1,
                          Text(
                            widget.name.trim(),
                            style: TextStyle(
                              color: ink,
                              fontSize: nameSize,
                              fontWeight: FontWeight.w900,
                              height: 1.06,
                              letterSpacing: narrow ? -1 : -2.4,
                            ),
                          )),
                    ],
                    SizedBox(height: narrow ? 7 : 12),
                    _entrance(
                        2,
                        Text.rich(
                          TextSpan(text: 'Welcome to ', children: [
                            TextSpan(
                                text: 'EduFlow', style: TextStyle(color: blue)),
                          ]),
                          style: TextStyle(
                            color: ink,
                            fontSize: welcomeSize,
                            fontWeight: FontWeight.w800,
                            height: 1.12,
                            letterSpacing: -.8,
                          ),
                        )),
                    const SizedBox(height: 5),
                    _entrance(
                        3,
                        Text(
                          widget.role,
                          style: TextStyle(
                            color: muted,
                            fontSize:
                                narrow ? 16 : (w * .018).clamp(18.0, 26.0),
                            fontWeight: FontWeight.w500,
                            height: 1.2,
                          ),
                        )),
                  ],
                ),
              ),
            ),
          ]),
        ),
      );
    });
  }
}
