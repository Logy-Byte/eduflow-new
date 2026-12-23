import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import '../widgets/student_form_controls.dart';

import '../core/api_service.dart';
import '../widgets/eduflow_ui_components.dart';

/// Opened from the link in the reset mail: <school>/?reset_token=...
/// Two fields, one call, then back to the sign-in card.
class ResetPasswordScreen extends StatefulWidget {
  final String token;
  final VoidCallback? onDone;

  const ResetPasswordScreen({super.key, required this.token, this.onDone});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;
  bool _done = false;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final pwd = _password.text;
    if (pwd.length < 8) {
      setState(() => _error = 'Use at least 8 characters.');
      return;
    }
    if (pwd != _confirm.text) {
      setState(() => _error = 'The two passwords do not match.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ApiService().post('/auth/reset-password', {
        'token': widget.token,
        'new_password': pwd,
      });
      if (!mounted) return;
      setState(() => _done = true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = _readable(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _readable(Object e) {
    final text = e.toString();
    final marker = text.indexOf('detail');
    if (marker != -1) {
      final match = RegExp(r'detail["\s:]+([^"}]+)').firstMatch(text);
      if (match != null) return match.group(1)!.trim();
    }
    return 'Could not change the password. Ask for a new link.';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Card(
            margin: const EdgeInsets.all(24),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: _done ? _success() : _form(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _success() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const EduFlowIcon(Icons.check_circle_outline, size: 42),
        const SizedBox(height: 12),
        const Text('Password changed',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        const Text('Sign in with the new password.',
            textAlign: TextAlign.center),
        const SizedBox(height: 18),
        EduFlowPillButton(
          label: 'Back to sign in',
          isFullWidth: true,
          onPressed: widget.onDone,
        ),
      ],
    );
  }

  Widget _form() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Set a new password',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        const Text('Choose something at least 8 characters long.'),
        const SizedBox(height: 18),
        TextField(
          controller: _password,
          obscureText: _obscure,
          decoration: InputDecoration(
            labelText: 'New password',
            prefixIcon: const EduFlowIcon(Icons.lock_outline, size: 20),
            suffixIcon: StudentPasswordEye(
                hidden: _obscure,
                enabled: true,
                toggle: () => setState(() => _obscure = !_obscure)),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _confirm,
          obscureText: _obscure,
          decoration: InputDecoration(
            labelText: 'Repeat the password',
            prefixIcon: const EduFlowIcon(Icons.lock_outline, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onSubmitted: (_) => _busy ? null : _submit(),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
        const SizedBox(height: 18),
        EduFlowPillButton(
          label: _busy ? 'Saving...' : 'Change password',
          isFullWidth: true,
          onPressed: _busy ? null : _submit,
        ),
      ],
    );
  }
}
