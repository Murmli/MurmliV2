import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/ink_outset.dart';
import '../../../ui_kit/foundations/app_spacing.dart';

class CompactCrashReportingSwitchView extends StatelessWidget {
  const CompactCrashReportingSwitchView({
    required this.value,
    required this.onChanged,
    super.key,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => InkOutset(
    child: SwitchListTile(
      contentPadding: InkOutset.contentPadding,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.small),
      ),
      title: Text(
        context.t.settings.crashReporting.send,
        style: TextTheme.of(context).bodyLarge,
      ),
      value: value,
      onChanged: onChanged,
    ),
  );
}
