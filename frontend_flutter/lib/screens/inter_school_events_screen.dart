import 'package:flutter/material.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../widgets/api_error_notice.dart';
import '../widgets/eduflow_toast.dart';

/// Invitations from other EduFlow schools, and inviting one to your own event.
class InterSchoolEventsScreen extends StatefulWidget {
  const InterSchoolEventsScreen({super.key});

  @override
  State<InterSchoolEventsScreen> createState() => _InterSchoolEventsScreenState();
}

class _InterSchoolEventsScreenState extends State<InterSchoolEventsScreen> {
  bool _loading = true;
  String? _error;
  List<dynamic> _invitations = [];
  List<dynamic> _events = [];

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
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(accept ? 'Accept this invitation?' : 'Decline this invitation?'),
        content: TextField(
          controller: ctl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Participants from our school (optional)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true), child: Text(accept ? 'Accept' : 'Decline')),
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
      EduFlowToast.show(context, accept ? 'Invitation accepted' : 'Invitation declined');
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setDialogState) => AlertDialog(
          title: const Text('Invite a school to an event'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<Map<String, dynamic>>(
                  value: event,
                  hint: const Text('Choose an event'),
                  decoration: const InputDecoration(labelText: 'Event'),
                  items: [
                    for (final e in _events)
                      DropdownMenuItem<Map<String, dynamic>>(
                        value: (e as Map).cast<String, dynamic>(),
                        child: Text((e['title'] ?? '').toString(),
                            style: const TextStyle(fontSize: 13)),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => event = v);
                  },
                ),
                TextField(
                  controller: schoolCtl,
                  decoration: const InputDecoration(
                    labelText: 'EduFlow school subdomain',
                    hintText: 'e.g. greenwood',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: outsideCtl,
                  decoration:
                      const InputDecoration(labelText: 'Or a school outside EduFlow (name)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (event == null) {
                  EduFlowToast.show(c, 'Pick an event first');
                  return;
                }
                Navigator.pop(c, true);
              },
              child: const Text('Invite'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || event == null) return;
    final chosenEvent = event!;
    final body = <String, dynamic>{};
    if (schoolCtl.text.trim().isNotEmpty) body['partner_slug'] = schoolCtl.text.trim();
    if (outsideCtl.text.trim().isNotEmpty) body['partner_name'] = outsideCtl.text.trim();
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Inter-school events'),
        actions: [
          IconButton(
            onPressed: _invite,
            icon: const Icon(Icons.add),
            tooltip: 'Invite a school to an event',
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? ApiErrorNotice(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const Text('Invitations to our school',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      const SizedBox(height: 6),
                      if (_invitations.isEmpty)
                        const Text('No invitations yet.',
                            style: TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)))
                      else
                        for (final raw in _invitations)
                          Builder(builder: (context) {
                            final inv = (raw as Map).cast<String, dynamic>();
                            final ev = (inv['event'] as Map?)?.cast<String, dynamic>() ?? {};
                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: ListTile(
                                title: Text((ev['title'] ?? '').toString(),
                                    style: const TextStyle(fontSize: 14)),
                                subtitle: Text(
                                  '${inv['host_school']} · ${ev['start_date'] ?? ''}'
                                  '${ev['location'] != null ? ' · ${ev['location']}' : ''}'
                                  ' · ${inv['status']}',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                trailing: (inv['status'] == 'invited')
                                    ? Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          TextButton(
                                            onPressed: () => _respond(inv, false),
                                            child: const Text('Decline',
                                                style: TextStyle(fontSize: 12)),
                                          ),
                                          FilledButton(
                                            onPressed: () => _respond(inv, true),
                                            child: const Text('Accept',
                                                style: TextStyle(fontSize: 12)),
                                          ),
                                        ],
                                      )
                                    : Text((inv['participants_count'] ?? '').toString()),
                              ),
                            );
                          }),
                      const SizedBox(height: 16),
                      const Text(
                        'Invite another EduFlow school by its subdomain, or record a school that does not use EduFlow by name. Each invitation only ever shares that one event.',
                        style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
    );
  }
}
