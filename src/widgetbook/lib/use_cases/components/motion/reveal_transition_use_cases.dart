import 'package:app/app/ui_kit/components/count_badge.dart';
import 'package:app/app/ui_kit/components/icon_tile.dart';
import 'package:app/app/ui_kit/components/motion/reveal_transition.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Manual progress',
  type: RevealTransition,
  path: '[Components]/Motion',
)
Widget manualProgressRevealTransition(BuildContext context) {
  final animation = AlwaysStoppedAnimation<double>(
    context.knobs.double.slider(
      label: 'Progress',
      initialValue: 0.5,
      min: 0,
      max: 1,
    ),
  );
  return Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RevealTransition(
          animation: animation,
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconTile(icon: Icons.shopping_cart),
              SizedBox(width: AppSpacing.space12),
              CountBadge(count: 12),
            ],
          ),
        ),
        const Divider(),
        Row(
          children: [
            RevealTransition(
              animation: animation,
              axis: RevealAxis.horizontal,
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconTile(icon: Icons.shopping_cart),
                  SizedBox(width: AppSpacing.space12),
                  CountBadge(count: 12),
                ],
              ),
            ),
            const VerticalDivider(),
          ],
        ),
      ],
    ),
  );
}
