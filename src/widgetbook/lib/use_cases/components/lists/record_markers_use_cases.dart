import 'package:app/app/ui_kit/components/lists/record_markers.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/specimen_wrap.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'States',
  type: RecordMarkers,
  path: '[Components]/Lists',
)
Widget statesRecordMarkers(BuildContext context) => SingleChildScrollView(
  padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
  child: SpecimenWrap(
    children: [
      for (final marker in RecordMarker.values)
        StateCell(
          label: marker.name,
          child: RecordMarkers(markers: {marker}),
        ),
      StateCell(
        label: 'Both',
        child: RecordMarkers(markers: RecordMarker.values.toSet()),
      ),
    ],
  ),
);
