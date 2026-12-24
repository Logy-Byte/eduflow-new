import '../core/responsive_layout.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'eduflow_record_title.dart';
import 'eduflow_ui_components.dart';

/// The academic workflow uses one full-screen route at a time instead of nested
/// modal sheets. Native back/keyboard focus and reduced-motion are preserved.
Future<T?> openAcademicPage<T>(BuildContext context, WidgetBuilder builder) {
  final reduced = MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.accessibleNavigationOf(context);
  return Navigator.of(context).push<T>(PageRouteBuilder<T>(
    transitionDuration: reduced ? Duration.zero : eduFlowIdentityForward,
    reverseTransitionDuration: reduced ? Duration.zero : eduFlowIdentityReverse,
    pageBuilder: (ctx, _, __) => builder(ctx),
    transitionsBuilder: (ctx, animation, _, child) => ClipRect(
        child: SlideTransition(
            position: Tween(begin: const Offset(.035, 0), end: Offset.zero)
                .animate(CurvedAnimation(
                    parent: animation, curve: Curves.easeOutCubic)),
            child: child)),
  ));
}

class AcademicPage extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Object? titleHeroTag;
  final List<Widget> children, actions;
  const AcademicPage(
      {super.key,
      required this.title,
      this.subtitle,
      this.titleHeroTag,
      required this.children,
      this.actions = const []});
  List<Widget> _responsiveChildren(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < 700 ||
        MediaQuery.textScalerOf(context).scale(14) > 18) return children;
    final result = <Widget>[];
    var index = 0;
    while (index < children.length) {
      final child = children[index];
      if (child is AcademicFact) {
        final facts = <Widget>[];
        while (index < children.length && children[index] is AcademicFact) {
          facts.add(children[index++]);
        }
        result.add(EduFlowCard(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch, children: facts),
        ));
        result.add(const SizedBox(height: 12));
      } else if (child is ButtonStyleButton) {
        final buttons = <Widget>[];
        while (
            index < children.length && children[index] is ButtonStyleButton) {
          buttons.add(children[index++]);
        }
        result.add(Wrap(
            alignment: WrapAlignment.end,
            spacing: 10,
            runSpacing: 8,
            children: buttons));
        result.add(const SizedBox(height: 8));
      } else {
        result.add(child);
        index++;
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final displayed = _responsiveChildren(context);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: MediaQuery.textScalerOf(context).scale(16) > 20
            ? 78
            : EduFlowResponsive.headerHeight(MediaQuery.sizeOf(context).width),
        leading: EduFlowBackButton.maybe(context),
        title: EduFlowRecordTitle(
            title: title,
            maxLines: 2,
            tag: titleHeroTag,
            style: Theme.of(context)
                .textTheme
                .titleLarge!
                .copyWith(fontWeight: FontWeight.w700)),
        actions: [
          for (final action in actions)
            Theme(
                data: Theme.of(context).copyWith(
                    iconButtonTheme: IconButtonThemeData(
                        style: eduFlowDetailActionStyle(context))),
                child: action),
        ],
      ),
      body: SafeArea(
          top: false,
          child: Center(
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: EduFlowResponsive.recordMaxWidth),
                  child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                      children: [
                        if (subtitle != null) ...[
                          Text(subtitle!,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant)),
                          const SizedBox(height: 16)
                        ],
                        for (var index = 0;
                            index < displayed.length;
                            index++) ...[
                          if (index > 0 &&
                              displayed[index] is ButtonStyleButton &&
                              displayed[index - 1] is ButtonStyleButton)
                            const SizedBox(height: 12),
                          _AcademicReveal(
                              index: index, child: displayed[index]),
                        ],
                      ])))),
    );
  }
}

class _AcademicReveal extends StatelessWidget {
  const _AcademicReveal({required this.index, required this.child});
  final int index;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 560),
      curve: Interval((index.clamp(0, 5) * .07).toDouble(), 1,
          curve: Curves.easeOutCubic),
      builder: (_, t, content) => Opacity(
          opacity: t,
          child: Transform.translate(
              offset: Offset(0, 6 * (1 - t)), child: content)),
      child: child,
    );
  }
}

class AcademicFact extends StatelessWidget {
  final String label, value;
  const AcademicFact(this.label, this.value, {super.key});
  static const _icons = <String, String>{
    'Type': 'Tag01',
    'Start date': 'Calendar01',
    'End date': 'Calendar02',
    'Results status': 'Shield02',
    'Class': 'School',
    'Subject': 'Book01',
    'Due date': 'CalendarCheck01',
    'Maximum marks': 'Award01',
    'Instructions': 'File01',
    'Submissions': 'CheckList',
    'Submission': 'File01',
    'Grade status': 'Award01',
    'Feedback': 'Comment01',
    'Description': 'File01',
    'Reason': 'File01',
    'Date': 'Calendar01',
    'Time': 'Clock01',
    'Status': 'Shield02',
    'Record': 'File01',
  };
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ...[
          EduFlowGlyph(
              name: _icons[label] ?? 'File01',
              size: 20,
              color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 10),
        ],
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 3),
          Text(value.isEmpty ? '—' : value,
              style: Theme.of(context).textTheme.bodyLarge),
        ])),
      ]));
}
