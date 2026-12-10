import 'package:app/app/ui_kit/components/sections/card_sliver.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/numbered_row.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _cardSliverDemo(CardSliverVariant variant) => CustomScrollView(
  slivers: [
    SliverPadding(
      padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
      sliver: CardSliver(
        variant: variant,
        sliver: SliverList.builder(
          itemCount: 5,
          itemBuilder: (context, index) =>
              NumberedRow(number: index + 1, showDivider: index > 0),
        ),
      ),
    ),
  ],
);

@widgetbook.UseCase(
  name: 'Elevated',
  type: CardSliver,
  path: '[Components]/Sections',
)
Widget elevatedCardSliver(BuildContext context) =>
    _cardSliverDemo(CardSliverVariant.elevated);

@widgetbook.UseCase(
  name: 'Tinted',
  type: CardSliver,
  path: '[Components]/Sections',
)
Widget tintedCardSliver(BuildContext context) =>
    _cardSliverDemo(CardSliverVariant.tinted);
