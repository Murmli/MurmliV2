import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/background_panel.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Dialog',
  type: AppTheme,
  path: '[Foundations]/Material',
)
Widget themedDialog(BuildContext context) {
  final texts = context.t.settings.account.signOutOfflineDialog;
  return FoundationPage(
    groups: [
      GroupCard(
        title: 'Dialog',
        child: BackgroundPanel(
          child: AlertDialog(
            insetPadding: EdgeInsets.zero,
            title: Text(texts.title),
            content: Text(texts.message),
            actions: [
              TextButton(onPressed: () {}, child: Text(texts.cancel)),
              FilledButton(onPressed: () {}, child: Text(texts.confirm)),
            ],
          ),
        ),
      ),
    ],
  );
}
