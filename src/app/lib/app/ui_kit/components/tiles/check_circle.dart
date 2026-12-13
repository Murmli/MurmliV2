import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_motion.dart';
import '../../foundations/app_symbols.dart';

const _diameter = 22.0;
const _maximumTextScale = 1.5;
const _borderWidth = 2.0;
const _checkSize = 16.0;

TextScaler _textScalerOf(BuildContext context) =>
    MediaQuery.textScalerOf(context).clamp(maxScaleFactor: _maximumTextScale);

double scaledCheckCircleDiameter(BuildContext context) =>
    _textScalerOf(context).scale(_diameter);

class CheckCircle extends StatelessWidget {
  const CheckCircle({required this.isChecked, super.key});

  final bool isChecked;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duration = AppMotion.short(context);
    final diameter = scaledCheckCircleDiameter(context);
    return ExcludeSemantics(
      child: AnimatedContainer(
        duration: duration,
        curve: AppMotion.curve,
        width: diameter,
        height: diameter,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isChecked ? colors.onTarget : colors.onTarget.withAlpha(0),
          border: Border.all(
            color: isChecked ? colors.onTarget : colors.inkTertiary,
            width: _borderWidth,
          ),
        ),
        child: AnimatedOpacity(
          opacity: isChecked ? 1 : 0,
          duration: duration,
          child: Icon(
            Symbols.check_rounded,
            size: _textScalerOf(context).scale(_checkSize),
            color: colors.surface,
          ),
        ),
      ),
    );
  }
}
