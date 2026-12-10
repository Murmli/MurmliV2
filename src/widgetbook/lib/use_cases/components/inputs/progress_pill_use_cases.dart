import 'package:app/app/ui_kit/components/inputs/progress_pill.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _centered(Widget pill) => Center(
  child: Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
    child: pill,
  ),
);

Widget _counter(BuildContext context, int checkedCount, int totalCount) =>
    _centered(
      ProgressPill(
        checkedCount: checkedCount,
        totalCount: totalCount,
        semanticsLabel: context.t.shoppingList.progress(
          checked: checkedCount,
          total: totalCount,
        ),
      ),
    );

@widgetbook.UseCase(
  name: 'Progress',
  type: ProgressPill,
  path: '[Components]/Inputs',
)
Widget progressProgressPill(BuildContext context) {
  final checkedCount = context.knobs.int.slider(
    label: 'Checked',
    initialValue: 2,
    min: 0,
    max: 100,
  );
  final totalCount = context.knobs.int.slider(
    label: 'Total',
    initialValue: 16,
    min: 1,
    max: 100,
  );
  return _counter(context, checkedCount, totalCount);
}

@widgetbook.UseCase(
  name: 'Empty rim',
  type: ProgressPill,
  path: '[Components]/Inputs',
)
Widget emptyRimProgressPill(BuildContext context) => _counter(context, 0, 5);

@widgetbook.UseCase(
  name: 'Complete',
  type: ProgressPill,
  path: '[Components]/Inputs',
)
Widget completeProgressPill(BuildContext context) => _counter(context, 16, 16);

@widgetbook.UseCase(
  name: 'Large text',
  type: ProgressPill,
  path: '[Components]/Inputs',
)
Widget largeTextProgressPill(BuildContext context) {
  final textScale = context.knobs.double.slider(
    label: 'Text scale',
    initialValue: 3,
    min: 1,
    max: 3,
  );
  return MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: TextScaler.linear(textScale)),
    child: _counter(context, 2, 16),
  );
}

@widgetbook.UseCase(
  name: 'Processing',
  type: ProgressPill,
  path: '[Components]/Inputs',
)
Widget processingProgressPill(BuildContext context) => _centered(
  ProgressPill(
    checkedCount: 0,
    totalCount: 0,
    isProcessing: true,
    semanticsLabel: context.t.shoppingList.entry.processing(text: 'Milch'),
  ),
);
