import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import '../screens/login_screen.dart';

class ApiErrorNotice extends StatelessWidget {
  final String message;
  final Future<void> Function() onRetry;
  final bool requiresSignIn;

  const ApiErrorNotice({
    super.key,
    required this.message,
    required this.onRetry,
    this.requiresSignIn = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          EduFlowIcon(Icons.cloud_off_outlined, color: colors.onErrorContainer, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: colors.onErrorContainer, fontSize: 12),
            ),
          ),
          if (requiresSignIn)
            TextButton(
              onPressed: () async {
                final signedIn = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => const LoginScreen(startAtForm: true),
                  ),
                );
                if (signedIn == true && context.mounted) await onRetry();
              },
              child: const Text('Sign In'),
            ),
          TextButton(
            onPressed: () => onRetry(),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}
