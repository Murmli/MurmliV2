import 'package:app/app/ui_kit/components/navigation/subpage_header.dart';
import 'package:app/app/ui_kit/components/round_icon_button.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: SubpageHeader,
  path: '[Components]/Navigation',
)
Widget defaultSubpageHeader(BuildContext context) => Align(
  alignment: AlignmentDirectional.topCenter,
  child: SubpageHeader(
    title: context.knobs.string(
      label: 'Title',
      initialValue: context.t.settings.title,
    ),
    backTooltip: MaterialLocalizations.of(context).backButtonTooltip,
    onBack: () {},
  ),
);

@widgetbook.UseCase(
  name: 'With trailing',
  type: SubpageHeader,
  path: '[Components]/Navigation',
)
Widget withTrailingSubpageHeader(BuildContext context) => Align(
  alignment: AlignmentDirectional.topCenter,
  child: SubpageHeader(
    title: context.t.shoppingList.menu.sortCategories,
    backTooltip: MaterialLocalizations.of(context).backButtonTooltip,
    onBack: () {},
    trailing: RoundIconButton(
      icon: Symbols.restart_alt_rounded,
      tooltip: context.t.shoppingList.categoryOrder.restoreDefault,
      onPressed: () {},
    ),
  ),
);
