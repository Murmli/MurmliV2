import 'package:app/app/features/settings/views/compact_crash_reporting_switch_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/value_demo.dart';

class CompactCrashReportingSwitchDemo extends StatelessWidget {
  const CompactCrashReportingSwitchDemo({super.key});

  @override
  Widget build(BuildContext context) => ValueDemo<bool>(
    key: const ValueKey('compactCrashReportingSwitch'),
    initialValue: true,
    builder: (context, isEnabled, onChanged) =>
        CompactCrashReportingSwitchView(value: isEnabled, onChanged: onChanged),
  );
}
