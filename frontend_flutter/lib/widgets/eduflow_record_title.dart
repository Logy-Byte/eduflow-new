import 'package:flutter/material.dart';

const eduFlowIdentityForward = Duration(milliseconds: 480);
const eduFlowIdentityReverse = Duration(milliseconds: 380);

/// Shared identity transition used by record directories and their detail
/// routes. The same semantic record travels from the tapped row to its header.
class EduFlowRecordTitle extends StatelessWidget {
  const EduFlowRecordTitle(
      {super.key,
      required this.title,
      required this.style,
      this.tag,
      this.maxLines = 1});
  final String title;
  final TextStyle style;
  final Object? tag;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final resolved = DefaultTextStyle.of(context)
        .style
        .merge(style)
        .copyWith(inherit: false);
    final label = Text(title,
        style: resolved, maxLines: maxLines, overflow: TextOverflow.ellipsis);
    if (tag == null ||
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context)) {
      return label;
    }
    return Hero(
      tag: tag!,
      transitionOnUserGestures: true,
      flightShuttleBuilder: (flightContext, animation, direction, from, to) {
        final source = (from.widget as Hero).child as Text;
        final destination = (to.widget as Hero).child as Text;
        return AnimatedBuilder(
          animation: animation,
          builder: (context, _) {
            final progress = direction == HeroFlightDirection.push
                ? animation.value
                : 1 - animation.value;
            return Material(
              type: MaterialType.transparency,
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  destination.data ?? title,
                  maxLines: destination.maxLines ?? 2,
                  overflow: TextOverflow.ellipsis,
                  style:
                      TextStyle.lerp(source.style, destination.style, progress),
                ),
              ),
            );
          },
        );
      },
      child: label,
    );
  }
}
