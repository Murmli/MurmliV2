import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/strings.g.dart';
import '../../ui_kit/foundations/app_spacing.dart';
import 'widgets/account/account_deletion_section.dart';
import 'widgets/account/account_id_section.dart';
import 'widgets/account/change_name_section.dart';
import 'widgets/account/sign_out_section.dart';
import 'widgets/language_section.dart';
import 'widgets/settings_subpage.dart';

@RoutePage()
class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context) => SettingsSubpage(
    title: context.t.settings.account.section,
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
  );
}
