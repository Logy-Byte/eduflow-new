import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';

/// Syntactic check only; the server remains authoritative for identity and access.
String? studentEmailError(String value, {bool required = false}) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return required ? 'Enter an email address' : null;
  return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(trimmed)
      ? null
      : 'Enter a valid email format';
}

class StudentFormLabel extends StatelessWidget {
  final String text;
  final bool required;
  const StudentFormLabel(this.text, {super.key, this.required = false});
  @override
  Widget build(BuildContext context) => Text.rich(
      TextSpan(children: [
        TextSpan(text: text),
        if (required)
          TextSpan(
              text: ' *',
              style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.w700)),
      ]),
      semanticsLabel: required ? '$text, required' : text);
}

/// Stable controller/focus ownership; show field validation on edits or focus loss.
class StudentFormField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final String? glyphName;
  final bool required, enabled, obscure;
  final String? hint, helperText, suffixText;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onSubmitted;
  final bool showValidation;
  final TextInputType? keyboardType;
  final TextCapitalization capitalization;
  final String? Function(String)? validate;
  final VoidCallback onChanged;
  final Widget? suffix;
  const StudentFormField(
      {super.key,
      required this.controller,
      required this.label,
      required this.icon,
      this.glyphName,
      required this.onChanged,
      this.required = false,
      this.enabled = true,
      this.obscure = false,
      this.hint,
      this.helperText,
      this.suffixText,
      this.textInputAction,
      this.autofillHints,
      this.onSubmitted,
      this.showValidation = false,
      this.keyboardType,
      this.capitalization = TextCapitalization.none,
      this.validate,
      this.suffix});
  @override
  State<StudentFormField> createState() => _StudentFormFieldState();
}

class _StudentFormFieldState extends State<StudentFormField> {
  final _focus = FocusNode();
  bool _touched = false;
  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
  }

  void _focusChanged() => setState(() {
        if (!_focus.hasFocus) _touched = true;
      });
  @override
  void dispose() {
    _focus.removeListener(_focusChanged);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final duration = MediaQuery.disableAnimationsOf(context) ||
            MediaQuery.accessibleNavigationOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    final isPassword = widget.suffix is StudentPasswordEye;
    return TextFormField(
      controller: widget.controller,
      focusNode: _focus,
      enabled: widget.enabled,
      obscureText: widget.obscure,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      autofillHints: widget.autofillHints,
      onFieldSubmitted: widget.onSubmitted,
      textCapitalization: widget.capitalization,
      autocorrect:
          widget.keyboardType != TextInputType.emailAddress && !isPassword,
      enableSuggestions: !isPassword,
      decoration: InputDecoration(
        label: StudentFormLabel(widget.label, required: widget.required),
        hintText: widget.hint,
        helperText: widget.helperText,
        helperMaxLines: 3,
        suffixText: widget.suffixText,
        errorText: _touched || widget.showValidation
            ? widget.validate?.call(widget.controller.text)
            : null,
        errorMaxLines: 3,
        // Bare, transparent stroke icon. The input reserves a standard
        // prefix slot, while the actual artwork stays 22 logical pixels.
        prefixIcon: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: TweenAnimationBuilder<Color?>(
            duration: duration,
            curve: Curves.easeOutCubic,
            tween: ColorTween(
                end: _focus.hasFocus ? cs.primary : cs.onSurfaceVariant),
            builder: (context, color, _) => widget.glyphName == null
                ? EduFlowIcon(widget.icon, size: 22, color: color)
                : EduFlowGlyph(name: widget.glyphName!, size: 22, color: color),
          ),
        ),
        suffixIcon: widget.suffix,
      ),
      onChanged: (_) {
        setState(() => _touched = true);
        widget.onChanged();
      },
    );
  }
}

class StudentValidationNotice extends StatelessWidget {
  final String message;
  const StudentValidationNotice(this.message, {super.key});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
        liveRegion: true,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: cs.secondaryContainer,
              borderRadius: BorderRadius.circular(12)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            EduFlowIcon(Icons.info_outline_rounded,
                size: 18, color: cs.onSecondaryContainer),
            const SizedBox(width: 8),
            Expanded(
                child: Text(message,
                    style: TextStyle(color: cs.onSecondaryContainer))),
          ]),
        ));
  }
}

class StudentPasswordEye extends StatelessWidget {
  final bool hidden, enabled;
  final VoidCallback toggle;
  const StudentPasswordEye(
      {super.key,
      required this.hidden,
      required this.enabled,
      required this.toggle});
  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    return IconButton(
      tooltip: hidden ? 'Show password' : 'Hide password',
      onPressed: enabled ? toggle : null,
      icon: TweenAnimationBuilder<double>(
        tween: Tween(end: hidden ? 0 : 1),
        duration: reduced ? Duration.zero : const Duration(milliseconds: 190),
        curve: Curves.easeInOutCubic,
        builder: (context, progress, _) => SizedBox.square(
          dimension: 22,
          child: CustomPaint(
            key: const ValueKey('password-eye-vector'),
            painter: _PasswordEyePainter(
                progress,
                IconTheme.of(context).color ??
                    Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ),
      ),
    );
  }
}

/// Both eyelids and the diagonal concealment mark are drawn on every frame;
/// unlike an asset swap, the toggle can reverse without a blank frame.
class _PasswordEyePainter extends CustomPainter {
  const _PasswordEyePainter(this.progress, this.ink);
  final double progress;
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final p = progress.clamp(0.0, 1.0);
    final openness = 1 - .70 * p;
    final paint = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final eye = Path()
      ..moveTo(2, 12)
      ..cubicTo(6, 12 - 9 * openness, 18, 12 - 9 * openness, 22, 12)
      ..cubicTo(18, 12 + 9 * openness, 6, 12 + 9 * openness, 2, 12)
      ..close();
    canvas.drawPath(eye, paint);
    if (p < .97) {
      paint.color = ink.withValues(alpha: ink.a * (1 - p));
      canvas.drawCircle(const Offset(12, 12), 3 * (1 - p), paint);
    }
    if (p > 0) {
      paint.color = ink.withValues(alpha: ink.a * p);
      canvas.drawLine(Offset(12 - 10 * p, 12 - 10 * p),
          Offset(12 + 10 * p, 12 + 10 * p), paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PasswordEyePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.ink != ink;
}

/// Generic aliases for academic and people forms; the earlier student names
/// remain stable for existing callers and tests.
typedef EduValidatedField = StudentFormField;
typedef EduRequiredLabel = StudentFormLabel;
String? eduRequiredTextError(String value, String message) =>
    value.trim().isEmpty ? message : null;
