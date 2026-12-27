import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_person_colors.dart';
import '../../foundations/app_spacing.dart';
import '../../foundations/app_symbols.dart';
import '../../foundations/app_typography.dart';

const _diameter = 28.0;
const _maximumTextScale = 1.5;

TextScaler _textScalerOf(BuildContext context) =>
    MediaQuery.textScalerOf(context).clamp(maxScaleFactor: _maximumTextScale);

double scaledPersonCircleDiameter(BuildContext context) =>
    _textScalerOf(context).scale(_diameter);

/// Has no semantics of its own, the widget around it names the person.
class PersonCircle extends StatelessWidget {
  /// A circle with the first letter of [name], neutral without a [color].
  const PersonCircle({required String this.name, this.color, super.key})
    : moreCount = null;

  /// A neutral circle for [moreCount] people without a circle of their own.
  const PersonCircle.more(int this.moreCount, {super.key})
    : name = null,
      color = null;

  final String? name;
  final PersonColor? color;
  final int? moreCount;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textScaler = _textScalerOf(context);
    final diameter = scaledPersonCircleDiameter(context);
    final letterColor = color?.letter ?? colors.inkSecondary;
    final text = switch (moreCount) {
      final count? => '+$count',
      null => _initialOf(name ?? ''),
    };
    return ExcludeSemantics(
      child: Container(
        width: diameter,
        height: diameter,
        alignment: Alignment.center,
        padding: const EdgeInsetsDirectional.all(AppSpacing.space4),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color?.fill ?? colors.surfaceSecondary,
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: text == null
              ? Icon(
                  Symbols.person_rounded,
                  size: textScaler.scale(AppIconSize.extraSmall),
                  color: letterColor,
                )
              : Text(
                  text,
                  textScaler: textScaler,
                  style: AppTypography.smallLabel.copyWith(
                    fontWeight: FontWeight.w700,
                    color: letterColor,
                  ),
                ),
        ),
      ),
    );
  }
}

String? _initialOf(String name) =>
    name.trim().characters.firstOrNull?.toUpperCase();
