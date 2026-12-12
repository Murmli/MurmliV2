import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_motion.dart';
import '../../foundations/app_symbols.dart';

const _diameter = 22.0;
const _borderWidth = 2.0;
const _checkSize = 16.0;

class CheckCircle extends StatelessWidget {
  const CheckCircle({required this.isChecked, super.key});

  final bool isChecked;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duration = AppMotion.short(context);
    return ExcludeSemantics(
      child: AnimatedContainer(
        duration: duration,
        curve: AppMotion.curve,
        width: _diameter,
        height: _diameter,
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
            size: _checkSize,
            color: colors.surface,
          ),
        ),
      ),
    );
  }
}
