import 'package:app/app/ui_kit/components/inputs/progress_pill.dart';
import 'package:app/app/ui_kit/components/motion/success_glow.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/value_demo.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _totalCount = 16;

@widgetbook.UseCase(
  name: 'Default',
  type: SuccessGlow,
  path: '[Components]/Motion',
)
Widget defaultSuccessGlow(BuildContext context) => Center(
  child: Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
    child: ValueDemo<bool>(
      key: const ValueKey('defaultSuccessGlow'),
      initialValue: false,
      builder: (context, isDone, onChanged) {
        final checkedCount = isDone ? _totalCount : _totalCount - 1;
        return GestureDetector(
          onTap: () => onChanged(!isDone),
          child: SuccessGlow(
            isActive: isDone,
            child: ProgressPill(
              checkedCount: checkedCount,
              totalCount: _totalCount,
              semanticsLabel: context.t.shoppingList.progress(
                checked: checkedCount,
                total: _totalCount,
              ),
            ),
          ),
        );
      },
    ),
  ),
);
