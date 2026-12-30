import 'package:app/app/ui_kit/components/compact_progress_indicator.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/specimen_wrap.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Sizes',
  type: CompactProgressIndicator,
  path: '[Components]',
)
Widget sizesCompactProgressIndicator(BuildContext context) =>
    SingleChildScrollView(
      padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
      child: SpecimenWrap(
        children: [
          for (final size in CompactProgressIndicatorSize.values)
            StateCell(
              label: size.name,
              child: CompactProgressIndicator(size: size),
            ),
        ],
      ),
    );
