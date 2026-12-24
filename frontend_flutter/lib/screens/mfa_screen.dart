import '../core/responsive_layout.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/eduflow_icon.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_module_scaffold.dart';

import 'package:flutter/material.dart';
import '../widgets/student_form_controls.dart';
import 'package:flutter/services.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../widgets/eduflow_toast.dart';

/// Two-factor sign-in for your own login: turn it on with an authenticator app,
/// keep recovery codes, or turn it off with a live code.
class MfaScreen extends StatefulWidget {
  const MfaScreen({super.key, this.detailRoute = false});
  final bool detailRoute;

  @override
  State<MfaScreen> createState() => _MfaScreenState();
}

class _MfaScreenState extends State<MfaScreen> {
  bool _isLoading = true;
  bool _enabled = false;
  String? _enabledAt;
  int _codesLeft = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService().get('/mfa/status');
      if (!mounted) return;
      final map = res is Map<String, dynamic> ? res : <String, dynamic>{};
      setState(() {
        _enabled = map['enabled'] == true;
        _enabledAt = map['enabled_at']?.toString();
        _codesLeft = (map['recovery_codes_left'] as num?)?.toInt() ?? 0;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _toast(friendlyError(e));
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    EduFlowToast.show(context, message);
  }

  Future<void> _startSetup() async {
    try {
      final res = await ApiService().post('/mfa/setup', {});
      if (!mounted) return;
      final map = res is Map<String, dynamic> ? res : <String, dynamic>{};
      final secret = map['secret']?.toString();
      final url = map['otpauth_url']?.toString();
      if (secret == null) {
        _toast('The server did not return a secret.');
        return;
      }
      final code = await showEduFlowModal<String>(
        context: context,
        builder: (ctx) => _SetupDialog(secret: secret, otpauthUrl: url),
      );
      if (code == null) return;
      final done = await ApiService().post('/mfa/enable', {'code': code});
      if (!mounted) return;
      final codes =
          done is Map<String, dynamic> ? done['recovery_codes'] : null;
      if (codes is List && codes.isNotEmpty) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => _RecoveryCodesDialog(
            codes: codes.map((c) => c.toString()).toList(),
          ),
        );
      }
      _toast('Two-factor sign-in is on');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _disable() async {
    final code = await showEduFlowModal<String>(
      context: context,
      builder: (ctx) => const _CodeDialog(
        title: 'Turn off two-factor sign-in',
        body:
            'Enter a code from your authenticator app, or one of your recovery codes.',
        action: 'Turn off',
      ),
    );
    if (code == null) return;
    try {
      await ApiService().post('/mfa/disable', {'code': code});
      _toast('Two-factor sign-in is off');
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  Future<void> _regenerate() async {
    final code = await showEduFlowModal<String>(
      context: context,
      builder: (ctx) => const _CodeDialog(
        title: 'New recovery codes',
        body:
            'Enter a live code from your authenticator app. The old recovery codes stop working.',
        action: 'Create codes',
      ),
    );
    if (code == null) return;
    try {
      final res = await ApiService().post('/mfa/recovery-codes', {
        'code': code,
      });
      if (!mounted) return;
      final codes = res is Map<String, dynamic> ? res['recovery_codes'] : null;
      if (codes is List && codes.isNotEmpty) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => _RecoveryCodesDialog(
            codes: codes.map((c) => c.toString()).toList(),
          ),
        );
      }
      await _load();
    } catch (e) {
      _toast(friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowModuleScaffold(
      detailRoute: widget.detailRoute,
      maxContentWidth: EduFlowResponsive.focusedMaxWidth,
      title: 'Two-factor sign-in',
      subtitle: 'Protect your account and manage recovery codes',
      icon: Icons.shield_outlined,
      onReload: _load,
      refreshEnabled: !_isLoading,
      body: _isLoading
          ? const Center(child: EduFlowLoadingIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                EduFlowModuleCard(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            EduFlowIcon(
                              _enabled
                                  ? Icons.verified_user_rounded
                                  : Icons.shield_outlined,
                              color: _enabled
                                  ? Colors.green.shade700
                                  : (isDark ? Colors.white54 : Colors.black45),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _enabled
                                    ? 'Two-factor sign-in is on'
                                    : 'Two-factor sign-in is off',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        EduFlowStatusBadge(
                          label: _enabled
                              ? 'Authenticator active'
                              : 'Password only',
                          textColor: _enabled
                              ? Colors.green
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _enabled
                              ? 'Your sign-in asks for a code from your authenticator app'
                                  '${_enabledAt == null ? '' : ' since ${_enabledAt!.split('T').first}'}. '
                                  'You have $_codesLeft recovery code(s) left.'
                              : 'Your login is protected by your password only. A code from an authenticator app makes it much harder for someone else to sign in as you.',
                          style: TextStyle(
                            fontSize: 13,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            if (!_enabled)
                              EduFlowPillButton(
                                onPressed: _startSetup,
                                icon: Icons.qr_code_2_rounded,
                                label: 'Set it up',
                              )
                            else ...[
                              OutlinedButton.icon(
                                onPressed: _regenerate,
                                icon: const EduFlowIcon(Icons.password_rounded),
                                label: const Text('New recovery codes'),
                              ),
                              TextButton.icon(
                                onPressed: _disable,
                                icon: const EduFlowIcon(
                                  Icons.lock_open_rounded,
                                ),
                                label: const Text('Turn it off'),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'How it works: you add this account to an authenticator app (Google Authenticator, Authy, 1Password), and the app shows a six-digit code that changes every 30 seconds. Keep the recovery codes somewhere safe: they are the way back in if you lose the phone.',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white54 : Colors.black45,
                  ),
                ),
              ],
            ),
    );
  }
}

class _SetupDialog extends StatefulWidget {
  final String secret;
  final String? otpauthUrl;

  const _SetupDialog({required this.secret, this.otpauthUrl});

  @override
  State<_SetupDialog> createState() => _SetupDialogState();
}

class _SetupDialogState extends State<_SetupDialog> {
  final _key = GlobalKey<FormState>();
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return EduFlowFormSheet(
      title: 'Set up two-factor sign-in',
      icon: Icons.security_outlined,
      body: Form(
        key: _key,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'In your authenticator app choose "Add account", then "Enter a setup key", and paste this:',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .primary
                      .withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        widget.secret,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copy the key',
                      icon: const EduFlowIcon(Icons.copy_rounded, size: 18),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: widget.secret));
                      },
                    ),
                  ],
                ),
              ),
              if (widget.otpauthUrl != null) ...[
                const SizedBox(height: 10),
                SelectableText(
                  'Or paste this link into the app: ${widget.otpauthUrl}',
                  style: const TextStyle(fontSize: 11),
                ),
              ],
              const SizedBox(height: 16),
              TextFormField(
                autovalidateMode: AutovalidateMode.onUserInteraction,
                controller: _code,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  label: StudentFormLabel('Code from the app', required: true),
                  hintText: '123456',
                ),
                validator: (v) {
                  final text = (v ?? '').trim();
                  if (text.length < 6) return 'Enter the six-digit code';
                  return null;
                },
              ),
              const SizedBox(height: 8),
              const Text(
                'Nothing changes until this code is confirmed, so a mistake here cannot lock you out.',
                style: TextStyle(fontSize: 11),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_key.currentState!.validate()) return;
            Navigator.pop(context, _code.text.trim());
          },
          child: const Text('Turn it on'),
        ),
      ],
    );
  }
}

class _CodeDialog extends StatefulWidget {
  final String title;
  final String body;
  final String action;

  const _CodeDialog({
    required this.title,
    required this.body,
    required this.action,
  });

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final _key = GlobalKey<FormState>();
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return EduFlowFormSheet(
      title: widget.title,
      icon: Icons.security_outlined,
      body: Form(
        key: _key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.body, style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 12),
            TextFormField(
              autovalidateMode: AutovalidateMode.onUserInteraction,
              controller: _code,
              decoration: const InputDecoration(
                  label: StudentFormLabel('Code', required: true)),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter a code' : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!_key.currentState!.validate()) return;
            Navigator.pop(context, _code.text.trim());
          },
          child: Text(widget.action),
        ),
      ],
    );
  }
}

class _RecoveryCodesDialog extends StatelessWidget {
  final List<String> codes;
  const _RecoveryCodesDialog({required this.codes});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Save your recovery codes'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Each code works once, if you lose your phone. They are shown only now.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(10),
              ),
              child: SelectableText(
                codes.join('\n'),
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: codes.join('\n')));
            Navigator.pop(context);
          },
          child: const Text('Copy and close'),
        ),
      ],
    );
  }
}
