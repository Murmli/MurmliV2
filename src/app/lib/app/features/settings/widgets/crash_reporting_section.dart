import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/lists/section_card.dart';
import 'crash_reporting_switch.dart';

class CrashReportingSection extends StatelessWidget {
  const CrashReportingSection({super.key});

  @override
  Widget build(BuildContext context) => SectionCard(
    title: context.t.settings.crashReporting.section,
    children: const [CrashReportingSwitch()],
  );
}
