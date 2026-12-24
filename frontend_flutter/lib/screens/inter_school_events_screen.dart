import '../core/responsive_layout.dart';
import '../widgets/eduflow_record_title.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/eduflow_pull_refresh.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/eduflow_paginator.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/read_only_record_page.dart';
import '../widgets/module_directory_row.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../widgets/student_form_controls.dart';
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
  final _searchController = TextEditingController();

  int _page = 0, _pageSize = 20;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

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

  Future<bool> _respond(Map<String, dynamic> invite, bool accept) async {
    if (invite['status'] != 'invited') return false;
    final ctl = TextEditingController();
    final ok = await showEduFlowForm<bool>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, setDialogState) {
        final count = int.tryParse(ctl.text.trim());
        final valid = ctl.text.trim().isEmpty || (count != null && count >= 0);
        return EduFlowDirtyGuard(
          dirty: ctl.text.isNotEmpty,
          child: EduFlowFormSheet(
            title:
                accept ? 'Accept this invitation?' : 'Decline this invitation?',
            icon: accept
                ? Icons.event_available_outlined
                : Icons.event_busy_outlined,
            body: TextField(
              controller: ctl,
              onChanged: (_) => setDialogState(() {}),
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Participants from our school (optional)',
                errorText: valid ? null : 'Enter a whole number of 0 or more',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(c).maybePop(),
                child: const Text('Cancel'),
              ),
              FilledButton.icon(
                onPressed: valid ? () => Navigator.pop(c, true) : null,
                icon: EduFlowIcon(
                    accept ? Icons.check_rounded : Icons.close_rounded),
                style: accept
                    ? null
                    : FilledButton.styleFrom(
                        backgroundColor: Theme.of(c).colorScheme.error,
                        foregroundColor: Theme.of(c).colorScheme.onError,
                      ),
                label: Text(accept ? 'Accept' : 'Decline'),
              ),
            ],
          ),
        );
      }),
    );
    if (ok != true || !mounted) return false;
    try {
      await ApiService().post('/events/invitations/${invite['id']}/respond', {
        'accept': accept,
        'participants_count': int.tryParse(ctl.text.trim()),
      });
      if (!mounted) return false;
      EduFlowToast.show(
          context, accept ? 'Invitation accepted' : 'Invitation declined');
      await _load();
      return true;
    } catch (e) {
      if (!mounted) return false;
      EduFlowToast.show(context, friendlyError(e));
      return false;
    }
  }

  String _displayDate(dynamic v) {
    final date = DateTime.tryParse(v?.toString() ?? '');
    return date == null
        ? 'Date not available'
        : DateFormat.yMMMd().format(date);
  }

  String _displayType(dynamic v) {
    final text = (v?.toString() ?? '').replaceAll('_', ' ').trim();
    return text.isEmpty
        ? 'Not available'
        : text[0].toUpperCase() + text.substring(1);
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
                        label: StudentFormLabel('Event', required: true),
                        prefixIcon: EduFlowIcon(Icons.event_available_outlined,
                            size: 20)),
                    items: [
                      for (final e in _events.whereType<Map>())
                        if (e['id'] != null && e['event_type'] != 'holiday')
                          DropdownMenuItem<String>(
                            value: e['id'].toString(),
                            child: Text(
                                [
                                  e['title'],
                                  _displayType(e['event_type']),
                                  _displayDate(e['start_date'])
                                ].where((v) => v != null).join(' · '),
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
                FilledButton.icon(
                  icon: const EduFlowIcon(Icons.send_rounded),
                  onPressed: event == null ||
                          (schoolCtl.text.trim().isEmpty ==
                              outsideCtl.text.trim().isEmpty)
                      ? null
                      : () => Navigator.pop(c, true),
                  label: const Text('Invite'),
                ),
              ],
            )),
      ),
    );
    if (ok != true ||
        event == null ||
        (schoolCtl.text.trim().isEmpty == outsideCtl.text.trim().isEmpty))
      return;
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
      appBar: context.findAncestorWidgetOfExactType<AppShell>() != null
          ? null
          : AppBar(
              leading: EduFlowBackButton.maybe(context),
              title: const Text('Inter-school events'),
            ),
      floatingActionButtonLocation: const EduFlowBoundedFabLocation(1120),
      floatingActionButton: EduFlowAdaptiveFab(
        onPressed: _invite,
        icon: const EduFlowIcon(Icons.add, size: 22),
        label: const Text('Invite school'),
        tooltip: 'Invite a school to an event',
      ),
      body: EduFlowPullRefresh(
        onRefresh: _load,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: EduFlowResponsive.directoryMaxWidth),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RoundedExpandableSearch(
                    key: const ValueKey('invitations-search'),
                    controller: _searchController,
                    initiallyExpanded: true,
                    hintText: 'Search invitations',
                    tooltip: 'Search invitations',
                    onChanged: (q) => setState(() {
                      _query = q;
                      _page = 0;
                    }),
                  ),
                  const SizedBox(height: 10),
                  if (!_loading && _error == null)
                    Text(
                        '${shown.length} invitations · ${_events.length} available events',
                        style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 8),
                  Expanded(
                    child: _loading
                        ? const Center(child: EduFlowLoadingIndicator())
                        : _error != null
                            ? ApiErrorNotice(message: _error!, onRetry: _load)
                            : EduFlowAdaptiveDirectoryList(
                                key: ValueKey((q, currentPage, _pageSize)),
                                padding: EdgeInsets.only(
                                  bottom: AppShell.floatingFabPadding(context,
                                      hasFab: true),
                                ),
                                itemCount: pageRows.length,
                                gap: 10,
                                header: [
                                  if (shown.isEmpty)
                                    Text(
                                        q.isEmpty
                                            ? 'No invitations yet.'
                                            : 'No matching invitations.',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall),
                                ],
                                footer: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    const SizedBox(height: 12),
                                    Text(
                                      'Invite another EduFlow school by its subdomain, or record a school that does not use EduFlow by name. Each invitation only ever shares that one event.',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                    const SizedBox(height: 8),
                                    if (shown.length > 10)
                                      EduFlowPaginator(
                                        totalItems: shown.length,
                                        page: currentPage,
                                        pageSize: _pageSize,
                                        onPageChanged: (v) =>
                                            setState(() => _page = v),
                                        onPageSizeChanged: (v) => setState(() {
                                          _pageSize = v;
                                          _page = 0;
                                        }),
                                      ),
                                  ],
                                ),
                                itemBuilder: (context, index) =>
                                    _invitationCard(Map<String, dynamic>.from(
                                        pageRows[index])),
                              ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _invitationCard(Map<String, dynamic> inv) {
    final ev = inv['event'] is Map
        ? Map<String, dynamic>.from(inv['event'] as Map)
        : <String, dynamic>{};
    final title = (ev['title'] ?? 'Invitation').toString();
    final identity = inv['id'] == null ? null : 'invitation-${inv['id']}';
    final pending = inv['status'] == 'invited';
    final scheme = Theme.of(context).colorScheme;
    final actions = <ModuleDirectoryAction>[
      if (pending) ...[
        ModuleDirectoryAction(
            Icons.check_rounded, 'Accept', () => _respond(inv, true),
            runFromDetail: () => _respond(inv, true)),
        ModuleDirectoryAction(
            Icons.close_rounded, 'Decline', () => _respond(inv, false),
            runFromDetail: () => _respond(inv, false), destructive: true),
      ],
    ];
    return EduFlowCard(
      onTap: () => showReadOnlyRecord(
        context,
        heading: 'Invitation details',
        titleHeroTag: identity,
        title: title,
        icon: Icons.event_available_outlined,
        fields: {
          'Host school': inv['host_school'],
          'Date': _displayDate(ev['start_date']),
          'Location': ev['location'],
          'Status': _displayType(inv['status']),
          'Participants': inv['participants_count'],
        },
        actions: actions,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: .09),
                borderRadius: BorderRadius.circular(12),
              ),
              child: EduFlowIcon(Icons.event_available_outlined,
                  size: 21, color: scheme.primary),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  EduFlowRecordTitle(
                      title: title,
                      tag: identity,
                      maxLines: 2,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall!
                          .copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (inv['host_school'] != null) inv['host_school'],
                      _displayDate(ev['start_date']),
                      if (ev['location'] != null) ev['location']
                    ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 10),
          EduFlowStatusBadge(
            label: _displayType(inv['status']),
            textColor: pending ? scheme.primary : scheme.onSurfaceVariant,
          ),
          const SizedBox(height: 10),
          if (pending)
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: () => _respond(inv, false),
                    style: TextButton.styleFrom(foregroundColor: scheme.error),
                    icon: const EduFlowIcon(Icons.close_rounded, size: 18),
                    label: const Text('Decline'),
                  ),
                  FilledButton.icon(
                    onPressed: () => _respond(inv, true),
                    icon: const EduFlowIcon(Icons.check_rounded, size: 18),
                    label: const Text('Accept'),
                  ),
                ],
              ),
            )
          else
            Text(
                inv['participants_count'] == null
                    ? 'Participants unavailable'
                    : '${inv['participants_count']} participants',
                style: Theme.of(context).textTheme.labelMedium),
        ],
      ),
    );
  }
}
