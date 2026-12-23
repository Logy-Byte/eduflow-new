import 'package:eduflow_app/core/constants.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
      'golden ratio budget is a design guide and harmonic stops are amber/teal',
      () {
    expect(
        AppConstants.goldenNeutralShare +
            AppConstants.goldenSupportShare +
            AppConstants.goldenAccentShare,
        closeTo(1, .0001));
    final hue = HSLColor.fromColor(AppConstants.primaryIndigo).hue;
    final amber =
        HSLColor.fromColor(AppConstants.goldenHarmonic(4, dark: false)).hue;
    final teal =
        HSLColor.fromColor(AppConstants.goldenHarmonic(5, dark: false)).hue;
    expect(amber, closeTo((hue + 4 * AppConstants.goldenAngle) % 360, 2));
    expect(teal, closeTo((hue + 5 * AppConstants.goldenAngle) % 360, 2));
    expect(amber, inInclusiveRange(35, 60));
    expect(teal, inInclusiveRange(165, 200));
  });

  for (final brightness in [Brightness.light, Brightness.dark]) {
    test('${brightness.name} neutral surfaces independent of selectable accent',
        () {
      final baseline =
          AppConstants.themeFor(AppConstants.primaryIndigo, brightness)
              .colorScheme;
      for (final choice in AppConstants.accentChoices) {
        final theme = AppConstants.themeFor(choice, brightness);
        final cs = theme.colorScheme;
        expect(cs.surface, baseline.surface);
        expect(cs.surfaceContainerHighest, baseline.surfaceContainerHighest);
        expect(cs.secondary, baseline.secondary);
        expect(cs.tertiary, baseline.tertiary);
        expect(theme.textTheme.bodyMedium?.fontFamily, 'Nunito');
        for (final surface in [
          cs.surface,
          cs.surfaceContainerLowest,
          cs.surfaceContainerLow,
          cs.surfaceContainer,
          cs.surfaceContainerHigh,
          cs.surfaceContainerHighest
        ]) {
          for (final ink in [
            cs.onSurface,
            cs.onSurfaceVariant,
            cs.primary,
            cs.secondary,
            cs.tertiary
          ]) {
            expect(AppConstants.contrastRatio(surface, ink),
                greaterThanOrEqualTo(4.5),
                reason:
                    '${brightness.name} ${choice.toARGB32()} ink ${ink.toARGB32()} on ${surface.toARGB32()}');
          }
        }
        for (final pair in [
          (cs.primary, cs.onPrimary),
          (cs.secondary, cs.onSecondary),
          (cs.tertiary, cs.onTertiary),
          (cs.error, cs.onError),
          (cs.primaryContainer, cs.onPrimaryContainer),
          (cs.secondaryContainer, cs.onSecondaryContainer),
          (cs.tertiaryContainer, cs.onTertiaryContainer),
          (cs.errorContainer, cs.onErrorContainer),
          (cs.inverseSurface, cs.onInverseSurface),
          (cs.inverseSurface, cs.inversePrimary),
        ]) {
          expect(AppConstants.contrastRatio(pair.$1, pair.$2),
              greaterThanOrEqualTo(4.5));
        }
        // Store/selection retains supplied hue even if shown at a readable tone.
        final oldHue = HSLColor.fromColor(choice).hue;
        final newHue = HSLColor.fromColor(cs.primary).hue;
        final delta = (oldHue - newHue).abs();
        expect(delta > 180 ? 360 - delta : delta, lessThan(4));
      }
    });
  }
}
