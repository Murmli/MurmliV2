import 'package:app/app/features/settings/views/compact_crash_reporting_switch_view.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/settings/compact_crash_reporting_switch_demo.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: CompactCrashReportingSwitchView,
  path: '[Features]/Settings',
)
Widget defaultCompactCrashReportingSwitchView(BuildContext context) =>
    const Center(
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: EdgeInsetsDirectional.all(AppSpacing.space24),
          child: CompactCrashReportingSwitchDemo(),
        ),
      ),
    );
