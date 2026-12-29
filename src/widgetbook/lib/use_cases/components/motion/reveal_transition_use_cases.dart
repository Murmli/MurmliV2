import 'package:app/app/ui_kit/components/count_badge.dart';
import 'package:app/app/ui_kit/components/icon_tile.dart';
import 'package:app/app/ui_kit/components/motion/reveal_transition.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/specimen_wrap.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _revealedRow = Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    IconTile(icon: Symbols.shopping_cart_rounded),
    SizedBox(width: AppSpacing.space12),
    CountBadge(count: 12),
  ],
);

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
        RevealTransition(animation: animation, child: _revealedRow),
        const Divider(),
        IntrinsicHeight(
          child: Row(
            children: [
              RevealTransition(
                animation: animation,
                axis: RevealAxis.horizontal,
                child: _revealedRow,
              ),
              const VerticalDivider(),
            ],
          ),
        ),
      ],
    ),
  );
}

@widgetbook.UseCase(
  name: 'States',
  type: RevealTransition,
  path: '[Components]/Motion',
)
Widget statesRevealTransition(BuildContext context) => SingleChildScrollView(
  padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
  child: SpecimenWrap(
    children: [
      for (final (label, progress) in const [
        ('Hidden', 0.0),
        ('Half', 0.5),
        ('Visible', 1.0),
      ])
        StateCell(
          label: label,
          child: RevealTransition(
            animation: AlwaysStoppedAnimation<double>(progress),
            child: _revealedRow,
          ),
        ),
    ],
  ),
);
