import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/background_panel.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Input field',
  type: AppTheme,
  path: '[Foundations]/Material',
)
Widget themedInputField(BuildContext context) {
  final strings = context.t;
  final label = strings.onboarding.emailSignIn.email;
  final decoration = InputDecoration(labelText: label);
  return FoundationPage(
    groups: [
      GroupCard(
        title: 'Input field',
        child: BackgroundPanel(
          child: Wrap(
            spacing: AppSpacing.space16,
            runSpacing: AppSpacing.space16,
            children: [
              StateCell(
                label: 'Enabled',
                width: stateCellWidth,
                child: TextField(decoration: decoration),
              ),
              StateCell(
                label: 'Focused',
                width: stateCellWidth,
                child: InputDecorator(decoration: decoration, isFocused: true),
              ),
              StateCell(
                label: 'Filled',
                width: stateCellWidth,
                child: TextFormField(
                  initialValue: label,
                  decoration: decoration,
                ),
              ),
              StateCell(
                label: 'Error',
                width: stateCellWidth,
                child: TextField(
                  decoration: InputDecoration(
                    labelText: label,
                    errorText:
                        strings.onboarding.emailSignIn.invalidCredentials,
                  ),
                ),
              ),
              StateCell(
                label: 'Disabled',
                width: stateCellWidth,
                child: TextField(enabled: false, decoration: decoration),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
