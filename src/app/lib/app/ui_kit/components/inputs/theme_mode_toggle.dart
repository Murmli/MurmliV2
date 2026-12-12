import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_haptics.dart';
import '../../foundations/app_motion.dart';
import '../../foundations/app_spacing.dart';
import 'theme_mode_toggle_painter.dart';

const _pillHeight = 64.0;
const _modes = [ThemeMode.light, ThemeMode.system, ThemeMode.dark];
const _labelAlignments = [
  AlignmentDirectional.centerStart,
  AlignmentDirectional.center,
  AlignmentDirectional.centerEnd,
];

class ThemeModeToggle extends StatelessWidget {
  const ThemeModeToggle({
    required this.value,
    required this.onChanged,
    required this.lightLabel,
    required this.systemLabel,
    required this.darkLabel,
    super.key,
  });

  final ThemeMode value;
  final ValueChanged<ThemeMode> onChanged;
  final String lightLabel;
  final String systemLabel;
  final String darkLabel;

  void _select(ThemeMode mode) {
    if (mode == value) {
      return;
    }
    unawaited(AppHaptics.selection());
    onChanged(mode);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final labelStyle = TextTheme.of(context).labelSmall!;
    final labels = [lightLabel, systemLabel, darkLabel];
    return Stack(
      children: [
        PositionedDirectional(
          top: 0,
          start: 0,
          end: 0,
          height: _pillHeight,
          child: ExcludeSemantics(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: _modes.indexOf(value) / 2),
              duration: AppMotion.medium(context),
              curve: AppMotion.curve,
              builder: (context, position, _) => CustomPaint(
                painter: ThemeModeTogglePainter(
                  position: position,
                  textDirection: Directionality.of(context),
                ),
              ),
            ),
          ),
        ),
        Row(
          children: [
            for (final (index, mode) in _modes.indexed)
              Expanded(
                child: Semantics(
                  container: true,
                  excludeSemantics: true,
                  inMutuallyExclusiveGroup: true,
                  checked: mode == value,
                  selected: mode == value,
                  label: labels[index],
                  onTap: () => _select(mode),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _select(mode),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(
                        top: _pillHeight + AppSpacing.space8,
                      ),
                      child: Align(
                        alignment: _labelAlignments[index],
                        child: Text(
                          labels[index],
                          style: labelStyle.copyWith(
                            color: mode == value
                                ? colors.primaryText
                                : colors.inkSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
