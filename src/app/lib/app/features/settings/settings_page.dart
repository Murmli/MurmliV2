import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/strings.g.dart';
import '../../ui_kit/foundations/app_spacing.dart';
import 'widgets/about_section.dart';
import 'widgets/account/account_card.dart';
import 'widgets/controls_section.dart';
import 'widgets/crash_reporting_section.dart';
import 'widgets/credits_card.dart';
import 'widgets/settings_subpage.dart';
import 'widgets/theme_section.dart';

@RoutePage()
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) => SettingsSubpage(
    title: context.t.settings.title,
    children: const [
      AccountCard(),
      SizedBox(height: AppSpacing.space12),
      CreditsCard(),
      SizedBox(height: AppSpacing.space12),
      ThemeSection(),
      SizedBox(height: AppSpacing.space12),
      ControlsSection(),
      SizedBox(height: AppSpacing.space12),
      CrashReportingSection(),
      SizedBox(height: AppSpacing.space12),
      AboutSection(),
    ],
  );
}
