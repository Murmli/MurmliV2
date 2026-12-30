import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';
import '../tiles/check_circle.dart';
import 'card_group.dart';

const _pulseHalfCycle = Duration(milliseconds: 700);
const _dimmedOpacity = 0.55;
const _quantityBarWidth = 32.0;
const _barHeight = 14.0;
const _barWidthFactors = [0.55, 0.4, 0.62, 0.35];

class PlaceholderRows extends StatefulWidget {
  const PlaceholderRows({
    required this.count,
    this.isAnimated = true,
    super.key,
  });

  final int count;
  final bool isAnimated;

  @override
  State<PlaceholderRows> createState() => _PlaceholderRowsState();
}

class _PlaceholderRowsState extends State<PlaceholderRows>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: _pulseHalfCycle,
  );
  late final _animation = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeInOut,
  );
  late final _opacity = Tween<double>(
    begin: 1,
    end: _dimmedOpacity,
  ).animate(_animation);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updatePulse();
  }

  @override
  void didUpdateWidget(PlaceholderRows oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updatePulse();
  }

  void _updatePulse() {
    if (widget.isAnimated && !MediaQuery.disableAnimationsOf(context)) {
      if (!_controller.isAnimating) {
        unawaited(_controller.repeat(reverse: true));
      }
    } else {
      _controller
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CardGroup(
      // CardGroup would raise each row to its minimum height for a child.
      children: [
        Column(
          children: [
            for (var index = 0; index < widget.count; index++) ...[
              if (index > 0)
                const Divider(
                  indent: AppSpacing.space16,
                  endIndent: AppSpacing.space16,
                ),
              _PlaceholderRow(
                opacity: _opacity,
                barWidthFactor:
                    _barWidthFactors[index % _barWidthFactors.length],
              ),
            ],
          ],
        ),
      ],
    ),
  );
}

class _PlaceholderRow extends StatelessWidget {
  const _PlaceholderRow({required this.opacity, required this.barWidthFactor});

  final Animation<double> opacity;
  final double barWidthFactor;

  @override
  Widget build(BuildContext context) {
    final color = context.colors.surfaceSecondary;
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: AppSpacing.space16,
        vertical: AppSpacing.space12,
      ),
      child: FadeTransition(
        opacity: opacity,
        child: Row(
          children: [
            SizedBox.square(
              dimension: scaledCheckCircleDiameter(context),
              child: DecoratedBox(
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            ),
            const SizedBox(width: AppSpacing.space12),
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: FractionallySizedBox(
                  widthFactor: barWidthFactor,
                  child: SizedBox(
                    height: _barHeight,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: const BorderRadius.all(
                          Radius.circular(_barHeight / 2),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.space12),
            SizedBox(
              width: _quantityBarWidth,
              height: _barHeight,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: const BorderRadius.all(
                    Radius.circular(_barHeight / 2),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
