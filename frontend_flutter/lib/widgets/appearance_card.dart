import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/constants.dart';
import '../state/auth_provider.dart';

/// Appearance choices for this device: light or dark, and the accent color.
class AppearanceCard extends StatelessWidget {
  const AppearanceCard({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Appearance', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text('Saved on this device only.', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Dark mode'),
              value: auth.isDarkMode,
              onChanged: (_) => auth.toggleDarkMode(),
            ),
            const SizedBox(height: 8),
            const Text('Accent color', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final c in AppConstants.accentChoices)
                  Semantics(
                    button: true,
                    selected: c.toARGB32() == auth.accent.toARGB32(),
                    label: 'Accent color ${AppConstants.accentChoices.indexOf(c) + 1}',
                    child: InkWell(
                      key: ValueKey('accent-${c.toARGB32()}'),
                      customBorder: const CircleBorder(),
                      onTap: () => auth.setAccent(c),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: c.toARGB32() == auth.accent.toARGB32() ? scheme.onSurface : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                        child: c.toARGB32() == auth.accent.toARGB32()
                            ? const Icon(Icons.check, color: Colors.white, size: 20)
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
