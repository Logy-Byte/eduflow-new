import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/eduflow_paginator.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/app_shell.dart';
import 'package:flutter/material.dart';
import '../widgets/eduflow_ui_components.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../widgets/api_error_notice.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_edit_guard.dart';
import '../widgets/eduflow_scroll_fab.dart';

/// Invitations from other EduFlow schools, and inviting one to your own event.
class InterSchoolEventsScreen extends StatefulWidget {
  const InterSchoolEventsScreen({super.key});

  @override
  State<InterSchoolEventsScreen> createState() =>
      _InterSchoolEventsScreenState();
}

class _InterSchoolEventsScreenState extends State<InterSchoolEventsScreen> {
  bool _loading = true;
  String? _error;
  List<dynamic> _invitations = [];
  List<dynamic> _events = [];
  String _query = '';

  int _page = 0, _pageSize = 20;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final invites = await ApiService().get('/events/invitations');
      final events = await ApiService().get('/events');
      if (!mounted) return;
      setState(() {
        _invitations = invites is List ? invites : const [];
        _events = events is List ? events : const [];
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _respond(Map<String, dynamic> invite, bool accept) async {
    final ctl = TextEditingController();
    final ok = await showEduFlowModal<bool>(
      context: context,
      builder: (c) => EduFlowFormSheet(
        title: accept ? 'Accept this invitation?' : 'Decline this invitation?',
        icon: Icons.event_available_outlined,
        body: TextField(
          controller: ctl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
              labelText: 'Participants from our school (optional)'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(accept ? 'Accept' : 'Decline')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiService().post('/events/invitations/${invite['id']}/respond', {
        'accept': accept,
        'participants_count': int.tryParse(ctl.text.trim()),
      });
      if (!mounted) return;
      EduFlowToast.show(
          context, accept ? 'Invitation accepted' : 'Invitation declined');
      await _load();
    } catch (e) {
      if (!mounted) return;
      EduFlowToast.show(context, friendlyError(e));
    }
  }

  Future<void> _invite() async {
    if (_events.isEmpty) {
      EduFlowToast.show(context, 'Create an event first');
      return;
    }
    Map<String, dynamic>? event;
    final schoolCtl = TextEditingController();
    final outsideCtl = TextEditingController();
    final ok = await showEduFlowModal<bool>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      builder: (c) => StatefulBuilder(
        builder: (c, setDialogState) => EduFlowDirtyGuard(
            dirty: event != null ||
                schoolCtl.text.isNotEmpty ||
                outsideCtl.text.isNotEmpty,
            child: EduFlowFormSheet(
              title: 'Invite a school to an event',
              icon: Icons.school_outlined,
              onClose: () => Navigator.of(c).maybePop(),
              body: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  EduFlowSearchSelect<String>(
                    value: event?['id']?.toString(),
                    isExpanded: true,
                    hint: const Text('Choose an event'),
                    decoration: const InputDecoration(
                        labelText: 'Event',
                        prefixIcon: EduFlowIcon(Icons.event_available_outlined,
                            size: 20)),
                    items: [
                      for (final e in _events.whereType<Map>())
                        if (e['id'] != null)
                          DropdownMenuItem<String>(
                            value: e['id'].toString(),
                            child: Text((e['title'] ?? '').toString(),
                                overflow: TextOverflow.ellipsis),
                          ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      final chosen = _events
                          .whereType<Map>()
                          .firstWhere((e) => e['id'].toString() == v);
                      setDialogState(
                          () => event = Map<String, dynamic>.from(chosen));
                    },
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: schoolCtl,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'EduFlow subdomain',
                      hintText: 'e.g. greenwood',
                      prefixIcon: EduFlowIcon(Icons.domain_outlined, size: 20),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: outsideCtl,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: const InputDecoration(
                        labelText: 'Outside school name',
                        helperText: 'Use this for schools outside EduFlow.',
                        prefixIcon:
                            EduFlowIcon(Icons.school_outlined, size: 20)),
                  ),
                ],
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.of(c).maybePop(),
                    child: const Text('Cancel')),
                FilledButton(
                  onPressed: event == null ||
                          (schoolCtl.text.trim().isEmpty &&
                              outsideCtl.text.trim().isEmpty)
                      ? null
                      : () => Navigator.pop(c, true),
                  child: const Text('Invite'),
                ),
              ],
            )),
      ),
    );
    if (ok != true || event == null) return;
    final chosenEvent = event!;
    final body = <String, dynamic>{};
    if (schoolCtl.text.trim().isNotEmpty)
      body['partner_slug'] = schoolCtl.text.trim();
    if (outsideCtl.text.trim().isNotEmpty)
      body['partner_name'] = outsideCtl.text.trim();
    if (body.isEmpty) return;
    try {
      await ApiService().post('/events/${chosenEvent['id']}/invite', body);
      if (!mounted) return;
      EduFlowToast.showSuccess(context, 'School added to the event');
    } catch (e) {
      if (!mounted) return;
      EduFlowToast.show(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final shown = _invitations.whereType<Map>().where((inv) {
      final event = inv['event'] is Map ? inv['event'] as Map : const {};
      return q.isEmpty ||
          [inv['host_school'], inv['status'], event['title'], event['location']]
              .any((v) => v?.toString().toLowerCase().contains(q) == true);
    }).toList();
    final currentPage =
        _page.clamp(0, shown.isEmpty ? 0 : (shown.length - 1) ~/ _pageSize);
    final pageRows =
        shown.skip(currentPage * _pageSize).take(_pageSize).toList();
    return Scaffold(
      appBar: AppBar(
        leading: EduFlowBackButton.maybe(context),
        title: const Text('Inter-school events'),
      ),
      floatingActionButton: EduFlowAdaptiveFab(
        onPressed: _invite,
        icon: const EduFlowIcon(Icons.add, size: 22),
        label: const Text('Invite school'),
        tooltip: 'Invite a school to an event',
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? ApiErrorNotice(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(16, 16, 16,
                        AppShell.floatingFabPadding(context, hasFab: true)),
                    children: [
                      EduFlowCard(
                        padding: const EdgeInsets.all(12),
                        child: Row(children: [
                          Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .primary
                                      .withValues(alpha: .10),
                                  borderRadius: BorderRadius.circular(10)),
                              child: EduFlowIcon(Icons.event_available_outlined,
                                  size: 20,
                                  color:
                                      Theme.of(context).colorScheme.primary)),
                          const SizedBox(width: 10),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text('School invitations',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                            fontWeight: FontWeight.w700)),
                                const SizedBox(height: 3),
                                Text(
                                    '${_invitations.length} invitations · ${_events.length} available events',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant))
                              ]))
                        ]),
                      ),
                      const SizedBox(height: 6),
                      RoundedExpandableSearch(
                          key: const ValueKey('invitations-search'),
                          initiallyExpanded: true,
                          hintText: 'Search invitations',
                          tooltip: 'Search invitations',
                          onChanged: (q) => setState(() {
                                _query = q;
                                _page = 0;
                              })),
                      const SizedBox(height: 10),
                      if (shown.isEmpty)
                        Text(
                            q.isEmpty
                                ? 'No invitations yet.'
                                : 'No matching invitations.',
                            style: TextStyle(
                                fontSize: 12.5, color: Color(0xFF94A3B8)))
                      else
                        for (final raw in pageRows)
                          Builder(builder: (context) {
                            final inv = (raw as Map).cast<String, dynamic>();
                            final ev = (inv['event'] as Map?)
                                    ?.cast<String, dynamic>() ??
                                {};
                            return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: EduFlowCard(
                                  onTap: () => showReadOnlyRecord(context,
                                      heading: 'Invitation details',
                                      title: '${ev['title'] ?? 'Invitation'}',
                                      icon: Icons.event_available_outlined,
                                      fields: {
                                        'Host school': inv['host_school'],
                                        'Date': ev['start_date'],
                                        'Location': ev['location'],
                                        'Status': inv['status'],
                                        'Participants':
                                            inv['participants_count']
                                      }),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text((ev['title'] ?? '').toString(),
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                    fontWeight:
                                                        FontWeight.w700)),
                                        const SizedBox(height: 4),
                                        Text(
                                            '${inv['host_school']} · ${ev['start_date'] ?? ''}${ev['location'] != null ? ' · ${ev['location']}' : ''} · ${inv['status']}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .onSurfaceVariant)),
                                        if (inv['status'] == 'invited') ...[
                                          const SizedBox(height: 10),
                                          Wrap(
                                              spacing: 8,
                                              runSpacing: 8,
                                              children: [
                                                TextButton(
                                                    onPressed: () =>
                                                        _respond(inv, false),
                                                    child:
                                                        const Text('Decline')),
                                                FilledButton(
                                                    onPressed: () =>
                                                        _respond(inv, true),
                                                    child: const Text('Accept'))
                                              ])
                                        ] else
                                          Text(
                                              '${inv['participants_count'] ?? ''}',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelMedium),
                                      ]),
                                ));
                          }),
                      if (shown.length > 10)
                        EduFlowPaginator(
                            totalItems: shown.length,
                            page: currentPage,
                            pageSize: _pageSize,
                            onPageChanged: (v) => setState(() => _page = v),
                            onPageSizeChanged: (v) => setState(() {
                                  _pageSize = v;
                                  _page = 0;
                                })),
                      const SizedBox(height: 16),
                      const Text(
                        'Invite another EduFlow school by its subdomain, or record a school that does not use EduFlow by name. Each invitation only ever shares that one event.',
                        style:
                            TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
    );
  }
}
