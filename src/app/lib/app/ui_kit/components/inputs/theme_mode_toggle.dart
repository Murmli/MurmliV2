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

class ThemeModeToggle extends StatefulWidget {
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

  @override
  State<ThemeModeToggle> createState() => _ThemeModeToggleState();
}

class _ThemeModeToggleState extends State<ThemeModeToggle>
    with SingleTickerProviderStateMixin {
  late final _position = AnimationController(
    vsync: this,
    value: _selectedPosition,
  );

  // Several drag updates can arrive before a build refreshes widget.value.
  late ThemeMode _selected = widget.value;
  bool _isDragging = false;
  double _unclampedDragPosition = 0;

  double get _selectedPosition => _modes.indexOf(_selected) / 2;

  @override
  void didUpdateWidget(ThemeModeToggle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _selected = widget.value;
      if (!_isDragging) {
        _settle();
      }
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  void _settle() {
    unawaited(
      _position.animateTo(
        _selectedPosition,
        duration: AppMotion.medium(context),
        curve: AppMotion.curve,
      ),
    );
  }

  void _select(ThemeMode mode) {
    if (mode == _selected) {
      return;
    }
    _selected = mode;
    unawaited(AppHaptics.selection());
    widget.onChanged(mode);
  }

  void _drag(DragUpdateDetails details) {
    if (!_isDragging) {
      _isDragging = true;
      _unclampedDragPosition = _position.value;
    }
    final travel = context.size!.width - _pillHeight;
    final direction = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    _unclampedDragPosition += direction * details.primaryDelta! / travel;
    _position.value = _unclampedDragPosition;
    _select(_modes[(_position.value * 2).round()]);
  }

  void _release() {
    _isDragging = false;
    _settle();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final labelStyle = TextTheme.of(context).labelSmall!;
    final labels = [widget.lightLabel, widget.systemLabel, widget.darkLabel];
    return GestureDetector(
      excludeFromSemantics: true,
      onHorizontalDragUpdate: _drag,
      onHorizontalDragEnd: (_) => _release(),
      child: Stack(
        children: [
          PositionedDirectional(
            top: 0,
            start: 0,
            end: 0,
            height: _pillHeight,
            child: ExcludeSemantics(
              child: AnimatedBuilder(
                animation: _position,
                builder: (context, _) => CustomPaint(
                  painter: ThemeModeTogglePainter(
                    position: _position.value,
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
                    checked: mode == widget.value,
                    selected: mode == widget.value,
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
                              color: mode == widget.value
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
      ),
    );
  }
}
