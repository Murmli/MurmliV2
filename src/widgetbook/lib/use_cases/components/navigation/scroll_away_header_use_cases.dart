import 'package:app/app/ui_kit/components/inputs/pill_input_field.dart';
import 'package:app/app/ui_kit/components/navigation/screen_header.dart';
import 'package:app/app/ui_kit/components/navigation/scroll_away_header.dart';
import 'package:app/app/ui_kit/components/round_icon_button.dart';
import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/numbered_row.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _rowCount = 40;

@widgetbook.UseCase(
  name: 'Default',
  type: ScrollAwayHeader,
  path: '[Components]/Navigation',
)
Widget defaultScrollAwayHeader(BuildContext context) => CustomScrollView(
  slivers: [
    ScrollAwayHeader(
      child: ScreenHeader(
        title: context.t.home.tabs.shoppingList.title,
        subtitle: context.t.home.comingSoon,
        trailing: RoundIconButton(
          icon: Symbols.more_horiz_rounded,
          tooltip: context.t.shoppingList.menu.tooltip,
          onPressed: () {},
        ),
      ),
    ),
    PinnedHeaderSliver(
      child: ColoredBox(
        color: context.colors.background,
        child: Padding(
          padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
          child: PillInputField(
            hint: context.t.shoppingList.entry.hint,
            label: context.t.shoppingList.entry.label,
            sendLabel: context.t.shoppingList.entry.send,
            attachLabel: context.t.shoppingList.entry.attach,
            onSubmitted: (_) {},
          ),
        ),
      ),
    ),
    SliverList.builder(
      itemCount: _rowCount,
      itemBuilder: (context, index) =>
          NumberedRow(number: index + 1, showDivider: index > 0),
    ),
  ],
);
