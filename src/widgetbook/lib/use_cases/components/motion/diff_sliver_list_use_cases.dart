import 'package:app/app/ui_kit/components/icon_tile.dart';
import 'package:app/app/ui_kit/components/motion/diff_sliver_list.dart';
import 'package:app/app/ui_kit/components/sections/card_sliver.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/numbered_row.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: DiffSliverList,
  path: '[Components]/Motion',
)
Widget defaultDiffSliverList(BuildContext context) =>
    const _DiffSliverListDemo();

class _DiffSliverListDemo extends StatefulWidget {
  const _DiffSliverListDemo();

  @override
  State<_DiffSliverListDemo> createState() => _DiffSliverListDemoState();
}

class _DiffSliverListDemoState extends State<_DiffSliverListDemo> {
  var _numbers = [1, 2, 3, 4, 5];
  var _nextNumber = 6;

  void _insertAtTop() => setState(() {
    _numbers = [_nextNumber++, ..._numbers];
  });

  void _remove(int number) => setState(() {
    _numbers = [
      for (final candidate in _numbers)
        if (candidate != number) candidate,
    ];
  });

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      SliverPadding(
        padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
        sliver: SliverToBoxAdapter(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: InkWell(
              onTap: _insertAtTop,
              child: const IconTile(icon: Symbols.add_rounded),
            ),
          ),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: AppSpacing.screenMargin,
        ),
        sliver: CardSliver(
          variant: CardSliverVariant.elevated,
          sliver: DiffSliverList<int>(
            items: _numbers,
            idOf: (number) => '$number',
            itemBuilder: (context, number, index) => NumberedRow(
              number: number,
              showDivider: index > 0,
              onTap: () => _remove(number),
            ),
          ),
        ),
      ),
    ],
  );
}
