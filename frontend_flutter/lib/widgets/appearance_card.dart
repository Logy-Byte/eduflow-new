import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/constants.dart';
import '../state/auth_provider.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_spring_switch.dart';
import 'theme_mode_reveal.dart';

/// Appearance choices for this device. The color selection is an actual
/// theme token, not a painted cosmetic indicator local to this screen.
class AppearanceCard extends StatelessWidget {
  const AppearanceCard({super.key});

  Future<void> _custom(BuildContext context, AuthProvider auth) async {
    final selected = await showEduFlowModal<Color>(
      context: context,
      builder: (_) => _AccentPicker(initial: auth.accent),
    );
    if (selected != null && context.mounted) await auth.setAccent(selected);
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.select((AuthProvider auth) => auth.isDarkMode);
    final accent = context.select((AuthProvider auth) => auth.accent);
    final auth = context.read<AuthProvider>();
    final scheme = Theme.of(context).colorScheme;
    final isCustom = !AppConstants.accentChoices
        .any((preset) => preset.toARGB32() == accent.toARGB32());
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Personalize this device',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text('Saved on this device only.',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
            const SizedBox(height: 12),
            ThemeRevealTrigger(
              onActivate: auth.toggleDarkMode,
              builder: (_, activate) => EduFlowSpringSwitchTile(
                key: const ValueKey('appearance-dark-toggle'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Dark mode'),
                value: dark,
                onChanged: (_) => activate(),
              ),
            ),
            const SizedBox(height: 10),
            const Divider(),
            const SizedBox(height: 16),
            const Text('Accent color',
                style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(
              'Choose a color for buttons and highlights. Blue is the default.',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 14,
              children: [
                for (var i = 0; i < AppConstants.accentChoices.length; i++)
                  _AccentSwatch(
                    key: ValueKey(
                        'accent-${AppConstants.accentChoices[i].toARGB32()}'),
                    label: AppConstants.accentChoiceNames[i],
                    color: AppConstants.accentChoices[i],
                    selected: accent.toARGB32() ==
                        AppConstants.accentChoices[i].toARGB32(),
                    onTap: () => auth.setAccent(AppConstants.accentChoices[i]),
                  ),
                _AccentSwatch(
                  key: const ValueKey('accent-other'),
                  label: 'Other',
                  color: isCustom ? accent : null,
                  selected: isCustom,
                  onTap: () => _custom(context, auth),
                  custom: true,
                ),
              ],
            ),
            const SizedBox(height: 16),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: scheme.surfaceContainerLow,
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(children: [
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Selected: ${AppConstants.accentHex(accent)}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccentSwatch extends StatelessWidget {
  const _AccentSwatch({
    super.key,
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
    this.custom = false,
  });
  final String label;
  final Color? color;
  final bool selected;
  final bool custom;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = this.color;
    final ink = color == null ||
            AppConstants.contrastRatio(Colors.white, color) <
                AppConstants.contrastRatio(Colors.black, color)
        ? Colors.black
        : Colors.white;
    final spoken = custom
        ? 'Other custom accent${color == null ? '' : ' ${AppConstants.accentHex(color)}'}'
        : '$label accent ${AppConstants.accentHex(color!)}';
    return Semantics(
      button: true,
      selected: selected,
      label: spoken,
      onTap: onTap,
      child: Tooltip(
        message: spoken,
        excludeFromSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          excludeFromSemantics: true,
          onTap: onTap,
          child: ExcludeSemantics(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      width: 2,
                      color: selected ? cs.onSurface : Colors.transparent,
                    ),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: color ?? cs.surfaceContainerHighest,
                      shape: BoxShape.circle,
                      border: Border.all(color: cs.outlineVariant),
                    ),
                    child: Center(
                      child: custom
                          ? EduFlowIcon(Icons.add,
                              size: 20,
                              color: color == null ? cs.onSurface : ink)
                          : selected
                              ? EduFlowIcon(Icons.check, color: ink, size: 20)
                              : null,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? cs.onSurface : cs.onSurfaceVariant,
                    )),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// HSL edits and text input are confined to this subtree. No global theme
/// work happens for every pointer movement; Apply commits the selected token.
class _AccentPicker extends StatefulWidget {
  const _AccentPicker({required this.initial});
  final Color initial;

  @override
  State<_AccentPicker> createState() => _AccentPickerState();
}

class _AccentPickerState extends State<_AccentPicker> {
  late Color _selected = widget.initial;
  late HSLColor _hsl = HSLColor.fromColor(widget.initial);
  late final TextEditingController _hex =
      TextEditingController(text: AppConstants.accentHex(widget.initial));
  bool _valid = true;

  void _choose(HSLColor value) {
    setState(() {
      _hsl = value;
      _selected = value.toColor();
      _valid = true;
      _hex.value = TextEditingValue(
        text: AppConstants.accentHex(_selected),
        selection: const TextSelection.collapsed(offset: 7),
      );
    });
  }

  void _typed(String text) {
    final color = AppConstants.parseAccentHex(text);
    setState(() {
      _valid = color != null;
      if (color != null) {
        _selected = color;
        _hsl = HSLColor.fromColor(color);
      }
    });
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  Widget _slider(
    BuildContext context, {
    required String label,
    required String display,
    required double value,
    required double max,
    required ValueChanged<double> change,
    required Color thumb,
    required List<Color> gradient,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
                child: Text(label,
                    style: const TextStyle(fontWeight: FontWeight.w600))),
            Text(display,
                style: TextStyle(
                    color: cs.onSurfaceVariant, fontWeight: FontWeight.w600)),
          ],
        ),
        Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
              left: 22,
              right: 22,
              child: Container(
                height: 10,
                decoration: BoxDecoration(
                    gradient: LinearGradient(colors: gradient),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: cs.outlineVariant)),
              ),
            ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: Colors.transparent,
                inactiveTrackColor: Colors.transparent,
                thumbColor: thumb,
                trackHeight: 10,
                overlayColor: cs.primary.withValues(alpha: .13),
                thumbShape: const RoundSliderThumbShape(
                  enabledThumbRadius: 10,
                  elevation: 1,
                  pressedElevation: 1,
                ),
              ),
              child: Semantics(
                label: label,
                child: Slider(
                  value: value,
                  max: max,
                  onChanged: change,
                  semanticFormatterCallback: (v) => max == 360
                      ? '${v.round()} degrees'
                      : '${(v * 100).round()} percent',
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ink = AppConstants.contrastRatio(Colors.white, _selected) >=
            AppConstants.contrastRatio(Colors.black, _selected)
        ? Colors.white
        : Colors.black;
    final natural = _hsl.withSaturation(1).withLightness(.5).toColor();
    return EduFlowFormSheet(
      title: 'Custom accent',
      subtitle: 'Choose a color or paste a HEX code.',
      icon: Icons.tune_rounded,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: _selected,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  AppConstants.accentHex(_selected),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('custom-accent-hex'),
            controller: _hex,
            onChanged: _typed,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'HEX color code',
              hintText: '#1756C3',
              errorText: _valid ? null : 'Enter 3 or 6 hexadecimal digits.',
            ),
          ),
          const SizedBox(height: 20),
          _slider(
            context,
            label: 'Hue',
            display: '${_hsl.hue.round()}°',
            value: _hsl.hue,
            max: 360,
            change: (v) => _choose(_hsl.withHue(v)),
            thumb: natural,
            gradient: [
              for (final h in [0, 60, 120, 180, 240, 300, 360])
                HSLColor.fromAHSL(1, h.toDouble(), 1, .5).toColor(),
            ],
          ),
          _slider(
            context,
            label: 'Saturation',
            display: '${(_hsl.saturation * 100).round()}%',
            value: _hsl.saturation,
            max: 1,
            change: (v) => _choose(_hsl.withSaturation(v)),
            thumb: _selected,
            gradient: [
              _hsl.withSaturation(0).toColor(),
              _hsl.withSaturation(1).toColor()
            ],
          ),
          _slider(
            context,
            label: 'Lightness',
            display: '${(_hsl.lightness * 100).round()}%',
            value: _hsl.lightness,
            max: 1,
            change: (v) => _choose(_hsl.withLightness(v)),
            thumb: _selected,
            gradient: [
              Colors.black,
              _hsl.withLightness(.5).toColor(),
              Colors.white
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Text and controls use a contrast-safe tone of this color in each mode.',
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('custom-accent-apply'),
          onPressed: _valid ? () => Navigator.of(context).pop(_selected) : null,
          child: const Text('Apply color'),
        ),
      ],
    );
  }
}
