import 'package:app/app/ui_kit/components/status_message.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/icon_choices.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(name: 'Default', type: StatusMessage, path: '[Components]')
Widget defaultStatusMessage(BuildContext context) => StatusMessage(
  icon: context.knobs.object.dropdown<IconData>(
    label: 'Icon',
    options: iconChoices.values.toList(),
    initialOption: Icons.shopping_cart,
    labelBuilder: (icon) =>
        iconChoices.entries.firstWhere((entry) => entry.value == icon).key,
  ),
  title: context.knobs.string(
    label: 'Title',
    initialValue: context.t.home.tabs.shoppingList.title,
  ),
  hint: context.t.home.comingSoon,
);

@widgetbook.UseCase(
  name: 'Without hint',
  type: StatusMessage,
  path: '[Components]',
)
Widget withoutHintStatusMessage(BuildContext context) => StatusMessage(
  icon: Icons.shopping_cart,
  title: context.t.home.tabs.shoppingList.title,
);

@widgetbook.UseCase(
  name: 'With action',
  type: StatusMessage,
  path: '[Components]',
)
Widget withActionStatusMessage(BuildContext context) => StatusMessage(
  icon: Icons.shopping_cart,
  title: context.t.home.tabs.shoppingList.title,
  hint: context.t.home.comingSoon,
  actionLabel: context.t.onboarding.emailSignIn.submit,
  onAction: () {},
);
