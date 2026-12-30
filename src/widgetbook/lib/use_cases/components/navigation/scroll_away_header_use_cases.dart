import 'package:app/app/features/credits/views/credit_balance_button.dart';
import 'package:app/app/features/shopping_list/models/sync_status/sync_status.dart';
import 'package:app/app/features/shopping_list/views/sync_status/sync_status_line.dart';
import 'package:app/app/ui_kit/components/inputs/pill_input_field.dart';
import 'package:app/app/ui_kit/components/navigation/screen_header.dart';
import 'package:app/app/ui_kit/components/navigation/scroll_away_header.dart';
import 'package:app/app/ui_kit/components/round_icon_button.dart';
import 'package:app/app/ui_kit/components/sections/sticky_section.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/numbered_row.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

import '../../../support/credits/sample_credits.dart';

const _rowCount = 40;

@widgetbook.UseCase(
  name: 'Default',
  type: ScrollAwayHeader,
  path: '[Components]/Navigation',
)
Widget defaultScrollAwayHeader(BuildContext context) => CustomScrollView(
  slivers: [
    const _Header(),
    SliverList.builder(
      itemCount: _rowCount,
      itemBuilder: (context, index) =>
          NumberedRow(number: index + 1, showDivider: index > 0),
    ),
  ],
);

@widgetbook.UseCase(
  name: 'Above sticky sections',
  type: ScrollAwayHeader,
  path: '[Components]/Navigation',
)
Widget aboveStickySectionsScrollAwayHeader(BuildContext context) {
  final tabs = context.t.home.tabs;
  return CustomScrollView(
    slivers: [
      const _Header(),
      for (final title in [tabs.recipes.title, tabs.planner.title])
        StickySection(
          header: Text(title, style: TextTheme.of(context).titleMedium),
          body: SliverList.builder(
            itemCount: _rowCount,
            itemBuilder: (context, index) =>
                NumberedRow(number: index + 1, showDivider: index > 0),
          ),
        ),
    ],
  );
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) => ScrollAwayHeader(
    top: ScreenHeader(
      title: context.t.home.tabs.shoppingList.title,
      trailing: RoundIconButton(
        icon: Symbols.more_horiz_rounded,
        tooltip: context.t.shoppingList.menu.tooltip,
        onPressed: () {},
      ),
      hasBottomGap: false,
    ),
    pinned: SyncStatusLine(
      status: SyncStatus.synced,
      waitingChangeCount: 0,
      checkedCount: 3,
      totalCount: 20,
      onTap: () {},
      trailing: CreditBalanceButton(state: sampleCredits(), onTap: () {}),
    ),
    bottom: Padding(
      padding: const EdgeInsetsDirectional.only(
        start: AppSpacing.screenMargin,
        end: AppSpacing.screenMargin,
        top: AppSpacing.space4,
        bottom: AppSpacing.space8,
      ),
      child: PillInputField(
        hint: context.t.shoppingList.entry.hint,
        label: context.t.shoppingList.entry.label,
        sendLabel: context.t.shoppingList.entry.send,
        attachLabel: context.t.shoppingList.entry.attach,
        onSubmitted: (_) {},
      ),
    ),
  );
}
