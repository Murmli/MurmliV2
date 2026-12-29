import 'package:app/app/ui_kit/components/tap_target.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(name: 'Default', type: TapTarget, path: '[Components]')
Widget defaultTapTarget(BuildContext context) => Center(
  child: Material(
    type: MaterialType.transparency,
    child: TapTarget(
      semanticLabel: context.t.shoppingList.menu.members,
      onTap: () {},
      child: const Icon(Symbols.group_rounded),
    ),
  ),
);
