import 'eduflow_form_sheet.dart';
import 'package:flutter/material.dart';

/// Read-only list of the subscription plans, as the server returns them.
/// There is no buy or upgrade action here: checkout and payment are not available in the app.
Future<void> showPlansDialog(BuildContext context,
    {required List<dynamic> plans, String? currentPlanName}) {
  String price(Map p) {
    final v = p['monthly_price'];
    if (v == null) return '';
    final cur = (p['currency'] ?? '').toString();
    final n = v is num
        ? (v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2))
        : v.toString();
    return '$cur $n / month'.trim();
  }

  return showEduFlowDataPage<void>(
    context: context,
    builder: (ctx) => EduFlowDataPage(
      title: const Text('Subscription plans'),
      body: SizedBox(
        width: double.infinity,
        child: plans.isEmpty
            ? const Text('No plans are listed.')
            : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final raw in plans)
                      Builder(builder: (_) {
                        final p = Map<String, dynamic>.from(raw as Map);
                        final features =
                            (p['features'] as List<dynamic>?) ?? const [];
                        final current = _isCurrent(p, currentPlanName);
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text('${p['name'] ?? ''}',
                                          style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.bold)),
                                    ),
                                    if (current)
                                      const Chip(
                                          label: Text('Current plan',
                                              style: TextStyle(fontSize: 11)),
                                          visualDensity: VisualDensity.compact),
                                  ],
                                ),
                                if (price(p).isNotEmpty)
                                  Text(price(p),
                                      style: TextStyle(
                                          color: Colors.grey.shade700,
                                          fontSize: 13)),
                                if ((p['description'] ?? '')
                                    .toString()
                                    .isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text('${p['description']}',
                                      style: TextStyle(
                                          color: Colors.grey.shade600,
                                          fontSize: 12)),
                                ],
                                const SizedBox(height: 6),
                                for (final f in features)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text('• $f',
                                        style: const TextStyle(fontSize: 12)),
                                  ),
                              ],
                            ),
                          ),
                        );
                      }),
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Close'))
      ],
    ),
  );
}

/// The organization stores a short plan name ("Academy") while /plans returns the full name
/// ("EduFlow Academy"), so match on the full name, the slug, or the full name ending in the short one.
bool _isCurrent(Map p, String? current) {
  final c = (current ?? '').trim().toLowerCase();
  if (c.isEmpty) return false;
  final name = (p['name'] ?? '').toString().toLowerCase();
  final slug = (p['slug'] ?? '').toString().toLowerCase();
  return name == c || slug == c || name.endsWith(' $c');
}
