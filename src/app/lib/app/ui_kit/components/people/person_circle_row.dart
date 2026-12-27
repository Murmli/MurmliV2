import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../foundations/app_spacing.dart';
import 'person_circle.dart';

/// Shows as many circles as fit into the width, the first ones first, and the
/// number of the others in a last circle. Needs a bounded width and, with
/// [onTap], a [Material] ancestor for the ink response.
class PersonCircleRow extends StatelessWidget {
  const PersonCircleRow({
    required this.circles,
    required this.semanticLabel,
    this.onTap,
    super.key,
  });

  final List<PersonCircle> circles;

  /// Names every person, also those without a visible circle.
  final String semanticLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final onTap = this.onTap;
    final diameter = scaledPersonCircleDiameter(context);
    final row = LayoutBuilder(
      builder: (context, constraints) {
        final slotCount = max(
          1,
          (constraints.maxWidth + AppSpacing.space4) ~/
              (diameter + AppSpacing.space4),
        );
        final visibleCount = circles.length <= slotCount
            ? circles.length
            : slotCount - 1;
        return Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: AppSpacing.space4,
          children: [
            ...circles.take(visibleCount),
            if (visibleCount < circles.length)
              PersonCircle.more(circles.length - visibleCount),
          ],
        );
      },
    );
    return Semantics(
      container: true,
      label: semanticLabel,
      button: onTap != null,
      onTap: onTap,
      excludeSemantics: true,
      child: onTap == null
          ? row
          : InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(AppRadius.small),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: kMinInteractiveDimension,
                  minHeight: kMinInteractiveDimension,
                ),
                child: Center(widthFactor: 1, heightFactor: 1, child: row),
              ),
            ),
    );
  }
}
