import 'package:app/app/features/settings/views/compact_crash_reporting_switch_view.dart';
import 'package:material_ui/material_ui.dart';

class CompactCrashReportingSwitchDemo extends StatefulWidget {
  const CompactCrashReportingSwitchDemo({super.key});

  @override
  State<CompactCrashReportingSwitchDemo> createState() =>
      _CompactCrashReportingSwitchDemoState();
}

class _CompactCrashReportingSwitchDemoState
    extends State<CompactCrashReportingSwitchDemo> {
  bool _isEnabled = true;

  @override
  Widget build(BuildContext context) => CompactCrashReportingSwitchView(
    value: _isEnabled,
    onChanged: (isEnabled) => setState(() => _isEnabled = isEnabled),
  );
}
