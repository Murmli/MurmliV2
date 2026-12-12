import 'package:app/app/ui_kit/components/count_badge.dart';
import 'package:app/app/ui_kit/components/icon_tile.dart';
import 'package:app/app/ui_kit/components/motion/reveal.dart';
import 'package:app/app/ui_kit/components/motion/reveal_transition.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(name: 'Default', type: Reveal, path: '[Components]/Motion')
Widget defaultReveal(BuildContext context) => Padding(
  padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Divider(),
      Reveal(
        isVisible: context.knobs.boolean(label: 'Visible', initialValue: true),
        child: const Padding(
          padding: EdgeInsetsDirectional.symmetric(
            vertical: AppSpacing.space12,
          ),
          child: IconTile(icon: Symbols.shopping_cart_rounded),
        ),
      ),
      const Divider(),
    ],
  ),
);

@widgetbook.UseCase(
  name: 'Horizontal',
  type: Reveal,
  path: '[Components]/Motion',
)
Widget horizontalReveal(BuildContext context) => Align(
  alignment: AlignmentDirectional.topStart,
  child: Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
    child: IntrinsicHeight(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const VerticalDivider(),
          Reveal(
            isVisible: context.knobs.boolean(
              label: 'Visible',
              initialValue: true,
            ),
            axis: RevealAxis.horizontal,
            child: const Padding(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: AppSpacing.space12,
              ),
              child: CountBadge(count: 12),
            ),
          ),
          const VerticalDivider(),
        ],
      ),
    ),
  ),
);
