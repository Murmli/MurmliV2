import 'package:app/app/ui_kit/components/notices/countdown_bar.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'In a snack bar',
  type: CountdownBar,
  path: '[Components]/Notices',
)
Widget snackBarCountdownBar(BuildContext context) {
  final seconds = context.knobs.int.slider(
    label: 'Seconds',
    initialValue: 4,
    min: 1,
    max: 10,
  );
  final deletion = context.t.shoppingList.deletion;
  return Align(
    alignment: AlignmentDirectional.bottomCenter,
    child: MediaQuery.removePadding(
      context: context,
      removeBottom: true,
      child: SnackBar(
        animation: kAlwaysCompleteAnimation,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.space8,
          children: [
            Text(deletion.multiple(count: 2)),
            CountdownBar(
              key: ValueKey(seconds),
              duration: Duration(seconds: seconds),
            ),
          ],
        ),
        action: SnackBarAction(label: deletion.undo, onPressed: () {}),
      ),
    ),
  );
}
