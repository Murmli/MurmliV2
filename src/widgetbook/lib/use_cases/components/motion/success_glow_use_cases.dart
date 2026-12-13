import 'package:app/app/ui_kit/components/inputs/progress_pill.dart';
import 'package:app/app/ui_kit/components/motion/success_glow.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _totalCount = 16;

class _SuccessGlowDemo extends StatefulWidget {
  const _SuccessGlowDemo();

  @override
  State<_SuccessGlowDemo> createState() => _SuccessGlowDemoState();
}

class _SuccessGlowDemoState extends State<_SuccessGlowDemo> {
  bool _isDone = false;

  @override
  Widget build(BuildContext context) {
    final checkedCount = _isDone ? _totalCount : _totalCount - 1;
    return GestureDetector(
      onTap: () => setState(() => _isDone = !_isDone),
      child: SuccessGlow(
        isActive: _isDone,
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
  }
}

@widgetbook.UseCase(
  name: 'Default',
  type: SuccessGlow,
  path: '[Components]/Motion',
)
Widget defaultSuccessGlow(BuildContext context) => const Center(
  child: Padding(
    padding: EdgeInsetsDirectional.all(AppSpacing.space24),
    child: _SuccessGlowDemo(),
  ),
);
