import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/strings.g.dart';
import '../../ui_kit/components/navigation/subpage_header.dart';
import '../../ui_kit/foundations/app_colors.dart';
import '../../ui_kit/foundations/app_spacing.dart';
import 'widgets/about_section.dart';
import 'widgets/account/account_deletion_section.dart';
import 'widgets/account/account_section.dart';
import 'widgets/controls_section.dart';
import 'widgets/crash_reporting_section.dart';
import 'widgets/language_section.dart';
import 'widgets/theme_section.dart';

@RoutePage()
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.background,
      body: Column(
        children: [
          SubpageHeader(
            title: context.t.settings.title,
            backTooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onBack: () => unawaited(context.router.maybePop()),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.screenMargin,
                0,
                AppSpacing.screenMargin,
                AppSpacing.space32,
              ),
              children: const [
                ThemeSection(),
                SizedBox(height: AppSpacing.space12),
                ControlsSection(),
                SizedBox(height: AppSpacing.space12),
                LanguageSection(),
                SizedBox(height: AppSpacing.space12),
                CrashReportingSection(),
                SizedBox(height: AppSpacing.space12),
                AccountSection(),
                SizedBox(height: AppSpacing.space12),
                AboutSection(),
                SizedBox(height: AppSpacing.space12),
                AccountDeletionSection(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
