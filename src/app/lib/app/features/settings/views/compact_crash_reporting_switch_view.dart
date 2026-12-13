import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';

class CompactCrashReportingSwitchView extends StatelessWidget {
  const CompactCrashReportingSwitchView({
    required this.value,
    required this.onChanged,
    super.key,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsetsDirectional.zero,
    title: Text(
      context.t.settings.crashReporting.send,
      style: TextTheme.of(context).bodyLarge,
    ),
    value: value,
    onChanged: onChanged,
  );
}
