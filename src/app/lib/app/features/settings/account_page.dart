import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/strings.g.dart';
import '../../ui_kit/components/navigation/subpage_header.dart';
import '../../ui_kit/foundations/app_colors.dart';
import '../../ui_kit/foundations/app_spacing.dart';
import 'widgets/account/account_deletion_section.dart';
import 'widgets/account/account_id_section.dart';
import 'widgets/account/change_name_section.dart';
import 'widgets/account/sign_out_section.dart';
import 'widgets/language_section.dart';

@RoutePage()
class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.background,
      body: Column(
        children: [
          SubpageHeader(
            title: context.t.settings.account.section,
            backTooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onBack: () => unawaited(context.router.maybePop()),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.screenMargin,
                AppSpacing.space16,
                AppSpacing.screenMargin,
                AppSpacing.space32,
              ),
              children: const [
                ChangeNameSection(),
                SizedBox(height: AppSpacing.space12),
                LanguageSection(),
                SizedBox(height: AppSpacing.space12),
                AccountIdSection(),
                SizedBox(height: AppSpacing.space12),
                SignOutSection(),
                SizedBox(height: AppSpacing.space32),
                AccountDeletionSection(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
