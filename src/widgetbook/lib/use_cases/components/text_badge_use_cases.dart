import 'package:app/app/ui_kit/components/text_badge.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(name: 'Default', type: TextBadge, path: '[Components]')
Widget defaultTextBadge(BuildContext context) => Center(
  child: Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
    child: TextBadge(
      label: context.knobs.string(
        label: 'Label',
        initialValue: context.t.home.comingSoon,
      ),
    ),
  ),
);

@widgetbook.UseCase(name: 'With icon', type: TextBadge, path: '[Components]')
Widget withIconTextBadge(BuildContext context) => Center(
  child: Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
    child: TextBadge(
      icon: Symbols.cloud_off_rounded,
      label: context.knobs.string(
        label: 'Label',
        initialValue: context.t.settings.account.changeNameOffline,
      ),
    ),
  ),
);

@widgetbook.UseCase(name: 'Tappable', type: TextBadge, path: '[Components]')
Widget tappableTextBadge(BuildContext context) => Center(
  child: Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
    child: Material(
      type: MaterialType.transparency,
      child: TextBadge(
        icon: Symbols.swap_horiz_rounded,
        label: context.knobs.string(
          label: 'Label',
          initialValue: context.t.shoppingList.sharing.members.offeredToYou,
        ),
        onTap: () {},
      ),
    ),
  ),
);
