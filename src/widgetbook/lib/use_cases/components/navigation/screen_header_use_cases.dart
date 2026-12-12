import 'package:app/app/ui_kit/components/navigation/screen_header.dart';
import 'package:app/app/ui_kit/components/round_icon_button.dart';
import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_list_names.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _settingsButton(BuildContext context) => IconButton(
  tooltip: context.t.home.settingsTooltip,
  icon: Icon(Icons.settings_outlined, color: context.colors.inkSecondary),
  onPressed: () {},
);

@widgetbook.UseCase(
  name: 'Default',
  type: ScreenHeader,
  path: '[Components]/Navigation',
)
Widget defaultScreenHeader(BuildContext context) => Align(
  alignment: AlignmentDirectional.topCenter,
  child: ScreenHeader(
    title: context.knobs.string(
      label: 'Title',
      initialValue: context.t.home.tabs.recipes.title,
    ),
    trailing: _settingsButton(context),
  ),
);

@widgetbook.UseCase(
  name: 'With subtitle',
  type: ScreenHeader,
  path: '[Components]/Navigation',
)
Widget withSubtitleScreenHeader(BuildContext context) => Align(
  alignment: AlignmentDirectional.topCenter,
  child: ScreenHeader(
    title: context.t.home.tabs.shoppingList.title,
    subtitle: context.t.home.comingSoon,
    trailing: _settingsButton(context),
  ),
);

@widgetbook.UseCase(
  name: 'Tappable title',
  type: ScreenHeader,
  path: '[Components]/Navigation',
)
Widget tappableTitleScreenHeader(BuildContext context) => Align(
  alignment: AlignmentDirectional.topCenter,
  child: ScreenHeader(
    title: context.t.home.tabs.shoppingList.title,
    subtitle: context.t.home.comingSoon,
    subtitleIcon: Icons.people_outline,
    onTitleTap: () {},
    titleTapHint: context.t.shoppingList.lists.switchHint,
    trailing: RoundIconButton(
      icon: Icons.settings_outlined,
      tooltip: context.t.home.settingsTooltip,
      onPressed: () {},
    ),
  ),
);

@widgetbook.UseCase(
  name: 'Long title',
  type: ScreenHeader,
  path: '[Components]/Navigation',
)
Widget longTitleScreenHeader(BuildContext context) => Align(
  alignment: AlignmentDirectional.topCenter,
  child: ScreenHeader(
    title: context.knobs.string(
      label: 'Title',
      initialValue: longSampleListName,
    ),
    subtitle: context.knobs.string(
      label: 'Subtitle',
      initialValue: context.t.settings.crashReporting.description,
    ),
    subtitleIcon: Icons.people_outline,
    onTitleTap: () {},
    titleTapHint: context.t.shoppingList.lists.switchHint,
    trailing: RoundIconButton(
      icon: Icons.settings_outlined,
      tooltip: context.t.home.settingsTooltip,
      onPressed: () {},
    ),
  ),
);
