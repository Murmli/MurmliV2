import 'dart:math' as math;

import 'package:app/app/ui_kit/components/inputs/progress_pill.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/specimen_wrap.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_items.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _centered(Widget pill) => Center(
  child: Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
    child: pill,
  ),
);

Widget _counterPill(BuildContext context, int checkedCount, int totalCount) =>
    ProgressPill(
      checkedCount: checkedCount,
      totalCount: totalCount,
      semanticsLabel: context.t.shoppingList.progress(
        checked: checkedCount,
        total: totalCount,
      ),
    );

Widget _counter(BuildContext context, int checkedCount, int totalCount) =>
    _centered(_counterPill(context, checkedCount, totalCount));

Widget _processingPill(
  BuildContext context,
  int checkedCount,
  int totalCount,
) => ProgressPill(
  checkedCount: checkedCount,
  totalCount: totalCount,
  isProcessing: true,
  semanticsLabel: context.t.shoppingList.entry.processing(
    text: sampleEntryItemName,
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
  return _counter(context, math.min(checkedCount, totalCount), totalCount);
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
Widget processingProgressPill(BuildContext context) =>
    _centered(_processingPill(context, 5, 8));

@widgetbook.UseCase(
  name: 'States',
  type: ProgressPill,
  path: '[Components]/Inputs',
)
Widget statesProgressPill(BuildContext context) => SingleChildScrollView(
  padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
  child: SpecimenWrap(
    children: [
      StateCell(label: 'Empty', child: _counterPill(context, 0, 8)),
      StateCell(label: 'In progress', child: _counterPill(context, 5, 8)),
      StateCell(label: 'Complete', child: _counterPill(context, 8, 8)),
      StateCell(label: 'Processing', child: _processingPill(context, 5, 8)),
      StateCell(
        label: 'Processing, no items',
        child: _processingPill(context, 0, 0),
      ),
    ],
  ),
);
