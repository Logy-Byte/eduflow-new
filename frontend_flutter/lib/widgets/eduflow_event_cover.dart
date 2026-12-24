import 'package:flutter/material.dart';
import 'eduflow_icon.dart';
import 'eduflow_record_title.dart';

class EduFlowEventCover extends StatelessWidget {
  const EduFlowEventCover(
      {super.key,
      required this.image,
      required this.title,
      required this.type,
      required this.date,
      required this.color,
      required this.onTap,
      this.description,
      this.location,
      this.menu,
      this.heroTag,
      this.published = true,
      this.sampleCover = false});

  final ImageProvider image;
  final String title, type, date;
  final String? description, location;
  final Color color;
  final VoidCallback onTap;
  final Widget? menu;
  final Object? heroTag;
  final bool published, sampleCover;

  /// Accept actual authorized API cover URLs, never invent a stock image.
  /// Only the explicitly synthetic preview fixture can use the bundled art.
  static ImageProvider? resolve(Map<String, dynamic> event) {
    if (event['preview_cover_asset'] ==
        'assets/illustrations/school-building.webp') {
      return const AssetImage('assets/illustrations/school-building.webp');
    }
    final raw = event['cover_image_url'] ?? event['image_url'];
    final uri = raw is String ? Uri.tryParse(raw.trim()) : null;
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) return null;
    return NetworkImage(uri.toString());
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: cs.outlineVariant)),
      child: InkWell(
        onTap: onTap,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AspectRatio(
              aspectRatio: 1.85,
              child: Stack(fit: StackFit.expand, children: [
                Image(
                    image: image,
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                    errorBuilder: (_, __, ___) => ColoredBox(
                        color: color.withValues(alpha: .12),
                        child: Center(
                            child: EduFlowIcon(Icons.event_note_rounded,
                                color: color, size: 40)))),
                PositionedDirectional(
                    top: 0,
                    end: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                          color: cs.surface,
                          borderRadius: const BorderRadiusDirectional.only(
                              bottomStart: Radius.circular(14))),
                      child: Text(
                          sampleCover
                              ? 'Sample cover'
                              : published
                                  ? 'Published'
                                  : 'Draft',
                          style: text.labelSmall
                              ?.copyWith(fontWeight: FontWeight.w700)),
                    )),
                PositionedDirectional(
                    bottom: 0,
                    start: 0,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 7),
                      decoration: BoxDecoration(
                          color: cs.surface,
                          borderRadius: const BorderRadiusDirectional.only(
                              topEnd: Radius.circular(15))),
                      child: Text(type,
                          style: text.labelSmall?.copyWith(
                              color: color, fontWeight: FontWeight.w800)),
                    )),
              ])),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                    child: EduFlowRecordTitle(
                        title: title,
                        tag: heroTag,
                        maxLines: 2,
                        style: text.titleMedium!
                            .copyWith(fontWeight: FontWeight.w800))),
                if (menu != null) menu!,
              ]),
              if (description != null && description!.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(description!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style:
                        text.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              ],
              const SizedBox(height: 10),
              Row(children: [
                EduFlowIcon(Icons.event_rounded, size: 16, color: color),
                const SizedBox(width: 6),
                Expanded(child: Text(date, style: text.bodySmall)),
              ]),
              if (location != null && location!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Row(children: [
                  EduFlowIcon(Icons.place_outlined,
                      size: 16, color: cs.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Expanded(
                      child: Text(location!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall
                              ?.copyWith(color: cs.onSurfaceVariant)))
                ]),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}
