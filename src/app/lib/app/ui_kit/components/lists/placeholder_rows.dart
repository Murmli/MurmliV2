import 'dart:async';

import 'package:flutter_hooks/flutter_hooks.dart';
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

final _pulseOpacity = Tween<double>(
  begin: 1,
  end: _dimmedOpacity,
).chain(CurveTween(curve: Curves.easeInOut));

class PlaceholderRows extends HookWidget {
  const PlaceholderRows({
    required this.count,
    this.isAnimated = true,
    super.key,
  });

  final int count;
  final bool isAnimated;

  @override
  Widget build(BuildContext context) {
    final controller = useAnimationController(duration: _pulseHalfCycle);
    final isPulsing = isAnimated && !MediaQuery.disableAnimationsOf(context);
    useEffect(() {
      if (isPulsing) {
        unawaited(controller.repeat(reverse: true));
      } else {
        controller
          ..stop()
          ..value = 0;
      }
      return null;
    }, [isPulsing]);
    final opacity = controller.drive(_pulseOpacity);
    return ExcludeSemantics(
      child: CardGroup(
        children: [
          for (var index = 0; index < count; index++)
            _PlaceholderRow(
              opacity: opacity,
              barWidthFactor: _barWidthFactors[index % _barWidthFactors.length],
            ),
        ],
      ),
    );
  }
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
