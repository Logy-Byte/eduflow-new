import 'package:flutter/material.dart';
import '../widgets/eduflow_illustrations.dart';
import '../widgets/eduflow_logo.dart';
import '../widgets/eduflow_ui_components.dart';

class WelcomeScreen extends StatelessWidget {
  final VoidCallback onContinue;
  const WelcomeScreen({super.key, required this.onContinue});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const EduFlowLogo(size: 48),
                  const SizedBox(height: 16),
                  Text('EduFlow', style: theme.textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.8)),
                  const SizedBox(height: 4),
                  Text('Smart School Management', style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 24),
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    padding: const EdgeInsets.all(12),
                    child: const Center(child: SchoolBuildingIllustration(size: 212)),
                  ),
                  const SizedBox(height: 24),
                  Text('Welcome to EduFlow', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text("Let's build a better learning\nexperience together", style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant, height: 1.5)),
                  const SizedBox(height: 24),
                  EduFlowPillButton(label: 'Get Started  ›', isFullWidth: true, height: 52, onPressed: onContinue),
                  const SizedBox(height: 8),
                  Center(child: TextButton(onPressed: onContinue, child: const Text('Skip for now'))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}