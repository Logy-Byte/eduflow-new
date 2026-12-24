import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api_service.dart';
import '../core/friendly_error.dart';
import 'eduflow_toast.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';
import 'student_form_controls.dart';

/// Lets the signed-in user change their own password.
/// Returns true when the password was changed.
Future<bool> showChangePassword(BuildContext context) async {
  final changed = await showEduFlowForm<bool>(
    context: context,
    builder: (ctx) => const _ChangePasswordDialog(),
  );
  if (changed == true && context.mounted) {
    EduFlowToast.showSuccess(context, 'Password changed.');
  }
  return changed == true;
}

/// Pure check used by the form and its tests. Returns an error text or null.
String? checkNewPassword(String current, String next, String confirm) {
  if (current.isEmpty) return 'Enter your current password';
  if (next.length < 8) return 'New password needs at least 8 characters';
  if (next == current) return 'New password must be different';
  if (next != confirm) return 'The two new passwords do not match';
  return null;
}

/// Stores the fresh token a password change returns, so this device is not signed out.
Future<void> keepSessionAfterPasswordChange(dynamic res) async {
  final token = res is Map ? res['access_token'] : null;
  if (token is! String || token.isEmpty) return;
  ApiService().setSession(token: token);
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('eduflow_token', token);
  } catch (_) {}
}

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog();

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  String? _error;
  bool _busy = false;
  bool _newStep = false;

  void _continue() {
    if (_current.text.isEmpty || _busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _newStep = true;
      _error = null;
    });
  }

  void _backToCurrent() {
    FocusScope.of(context).unfocus();
    _next.clear();
    _confirm.clear();
    setState(() {
      _newStep = false;
      _error = null;
    });
  }

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final problem = checkNewPassword(_current.text, _next.text, _confirm.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ApiService().post('/auth/change-password', {
        'current_password': _current.text,
        'new_password': _next.text,
      });
      // The server signs out the user's other sessions on a password change and
      // returns a fresh token so this device stays signed in.
      await keepSessionAfterPasswordChange(res);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = friendlyError(e);
      });
    }
  }

  bool _hideCurrent = true;
  bool _hideNext = true;
  bool _hideConfirm = true;

  @override
  Widget build(BuildContext context) {
    return EduFlowDirtyGuard(
        dirty: _current.text.isNotEmpty ||
            _next.text.isNotEmpty ||
            _confirm.text.isNotEmpty,
        saving: _busy,
        child: EduFlowFormSheet(
          title: 'Change password',
          subtitle: _newStep
              ? 'Step 2 of 2 · Choose a new password'
              : 'Step 1 of 2 · Enter your current password',
          icon: Icons.lock_reset_rounded,
          error: _error,
          onClose: _busy ? () {} : () => Navigator.maybePop(context, false),
          body: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!_newStep) ...[
                StudentFormField(
                  key: const ValueKey('current-password-step'),
                  controller: _current,
                  label: 'Current password',
                  icon: Icons.lock_outline_rounded,
                  required: true,
                  enabled: !_busy,
                  obscure: _hideCurrent,
                  validate: (v) =>
                      v.isEmpty ? 'Enter your current password' : null,
                  onChanged: () => setState(() {}),
                  suffix: StudentPasswordEye(
                      hidden: _hideCurrent,
                      enabled: !_busy,
                      toggle: () =>
                          setState(() => _hideCurrent = !_hideCurrent)),
                ),
                const SizedBox(height: 8),
                const Text(
                    'Your current password is verified securely when you save the change.'),
              ] else ...[
                StudentFormField(
                  key: const ValueKey('new-password-step'),
                  controller: _next,
                  label: 'New password',
                  icon: Icons.lock_outline_rounded,
                  required: true,
                  enabled: !_busy,
                  obscure: _hideNext,
                  helperText: 'At least 8 characters',
                  validate: (v) => v.length < 8
                      ? 'New password needs at least 8 characters'
                      : v == _current.text
                          ? 'New password must be different'
                          : null,
                  onChanged: () => setState(() {}),
                  suffix: StudentPasswordEye(
                      hidden: _hideNext,
                      enabled: !_busy,
                      toggle: () => setState(() => _hideNext = !_hideNext)),
                ),
                const SizedBox(height: 16),
                StudentFormField(
                  controller: _confirm,
                  label: 'Confirm new password',
                  icon: Icons.lock_outline_rounded,
                  required: true,
                  enabled: !_busy,
                  obscure: _hideConfirm,
                  validate: (v) => v.isEmpty || v != _next.text
                      ? 'The two new passwords do not match'
                      : null,
                  onChanged: () => setState(() {}),
                  suffix: StudentPasswordEye(
                      hidden: _hideConfirm,
                      enabled: !_busy,
                      toggle: () =>
                          setState(() => _hideConfirm = !_hideConfirm)),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed:
                  _busy ? null : () => Navigator.maybePop(context, false),
              child: const Text('Cancel'),
            ),
            if (_newStep)
              TextButton(
                  onPressed: _busy ? null : _backToCurrent,
                  child: const Text('Back')),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _busy
                  ? null
                  : !_newStep
                      ? (_current.text.isEmpty ? null : _continue)
                      : checkNewPassword(
                                  _current.text, _next.text, _confirm.text) !=
                              null
                          ? null
                          : _save,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : Text(_newStep ? 'Change password' : 'Continue'),
            ),
          ],
        ));
  }
}
