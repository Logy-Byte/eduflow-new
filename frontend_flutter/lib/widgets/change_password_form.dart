import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/api_service.dart';
import '../core/friendly_error.dart';

/// Lets the signed-in user change their own password.
/// Returns true when the password was changed.
Future<bool> showChangePassword(BuildContext context) async {
  final changed = await showDialog<bool>(
    context: context,
    builder: (ctx) => const _ChangePasswordDialog(),
  );
  if (changed == true && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Password changed.')));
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

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Change password'),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _current,
                obscureText: true,
                decoration:
                    const InputDecoration(labelText: 'Current password'),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _next,
                obscureText: true,
                decoration: const InputDecoration(
                    labelText: 'New password',
                    helperText: 'At least 8 characters'),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _confirm,
                obscureText: true,
                decoration:
                    const InputDecoration(labelText: 'Confirm new password'),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: _busy ? null : _save,
            child: const Text('Change password')),
      ],
    );
  }
}
