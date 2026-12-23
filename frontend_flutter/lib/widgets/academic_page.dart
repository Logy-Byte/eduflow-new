import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';

/// The academic workflow uses one full-screen route at a time instead of nested
/// modal sheets. Native back/keyboard focus and reduced-motion are preserved.
Future<T?> openAcademicPage<T>(BuildContext context, WidgetBuilder builder) {
  final reduced = MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.accessibleNavigationOf(context);
  return Navigator.of(context).push<T>(PageRouteBuilder<T>(
    transitionDuration:
        reduced ? Duration.zero : const Duration(milliseconds: 200),
    reverseTransitionDuration:
        reduced ? Duration.zero : const Duration(milliseconds: 160),
    pageBuilder: (ctx, _, __) => builder(ctx),
    transitionsBuilder: (ctx, animation, _, child) => FadeTransition(
        opacity: animation,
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
  final List<Widget> children, actions;
  const AcademicPage(
      {super.key,
      required this.title,
      this.subtitle,
      required this.children,
      this.actions = const []});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            leading: EduFlowBackButton.maybe(context),
            title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
            actions: actions),
        body: SafeArea(
            top: false,
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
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
                              index < children.length;
                              index++) ...[
                            if (index > 0 &&
                                children[index] is ButtonStyleButton &&
                                children[index - 1] is ButtonStyleButton)
                              const SizedBox(height: 12),
                            children[index],
                          ],
                        ])))),
      );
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
  };
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        EduFlowGlyph(
            name: _icons[label] ?? 'Info',
            size: 20,
            color: Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(width: 10),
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
