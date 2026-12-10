import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _cellWidth = 280.0;

@widgetbook.UseCase(
  name: 'Buttons',
  type: AppTheme,
  path: '[Foundations]/Material',
)
Widget themedButtons(BuildContext context) => FoundationPage(
  groups: [
    _ButtonRow(
      title: 'FilledButton',
      buttonBuilder: (onPressed) => FilledButton(
        onPressed: onPressed,
        child: Text(context.t.onboarding.emailSignIn.submit),
      ),
    ),
    _ButtonRow(
      title: 'OutlinedButton',
      buttonBuilder: (onPressed) => OutlinedButton(
        onPressed: onPressed,
        child: Text(context.t.onboarding.continueWithGoogle),
      ),
    ),
    _ButtonRow(
      title: 'TextButton',
      buttonBuilder: (onPressed) => TextButton(
        onPressed: onPressed,
        child: Text(context.t.settings.account.signOutOfflineDialog.cancel),
      ),
    ),
  ],
);

class _ButtonRow extends StatelessWidget {
  const _ButtonRow({required this.title, required this.buttonBuilder});

  final String title;
  final Widget Function(VoidCallback? onPressed) buttonBuilder;

  @override
  Widget build(BuildContext context) => GroupCard(
    title: title,
    child: Wrap(
      spacing: AppSpacing.space16,
      runSpacing: AppSpacing.space16,
      children: [
        StateCell(
          label: 'Enabled',
          width: _cellWidth,
          child: buttonBuilder(() {}),
        ),
        StateCell(
          label: 'Disabled',
          width: _cellWidth,
          child: buttonBuilder(null),
        ),
      ],
    ),
  );
}
