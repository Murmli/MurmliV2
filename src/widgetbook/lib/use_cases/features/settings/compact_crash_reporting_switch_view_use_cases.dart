import 'package:app/app/features/settings/views/compact_crash_reporting_switch_view.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: CompactCrashReportingSwitchView,
  path: '[Features]/Settings',
)
Widget defaultCompactCrashReportingSwitchView(BuildContext context) =>
    const Center(
      child: Padding(
        padding: EdgeInsetsDirectional.all(AppSpacing.space24),
        child: Material(
          type: MaterialType.transparency,
          child: _CompactCrashReportingSwitchDemo(),
        ),
      ),
    );

class _CompactCrashReportingSwitchDemo extends StatefulWidget {
  const _CompactCrashReportingSwitchDemo();

  @override
  State<_CompactCrashReportingSwitchDemo> createState() =>
      _CompactCrashReportingSwitchDemoState();
}

class _CompactCrashReportingSwitchDemoState
    extends State<_CompactCrashReportingSwitchDemo> {
  bool _isEnabled = true;

  @override
  Widget build(BuildContext context) => CompactCrashReportingSwitchView(
    value: _isEnabled,
    onChanged: (isEnabled) => setState(() => _isEnabled = isEnabled),
  );
}
