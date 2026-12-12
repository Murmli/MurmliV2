import 'package:app/app/ui_kit/components/count_badge.dart';
import 'package:app/app/ui_kit/components/icon_tile.dart';
import 'package:app/app/ui_kit/components/sections/card_sliver.dart';
import 'package:app/app/ui_kit/components/sections/sticky_section.dart';
import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/numbered_row.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _rowCount = 40;

@widgetbook.UseCase(
  name: 'Default',
  type: StickySection,
  path: '[Components]/Sections',
)
Widget defaultStickySection(BuildContext context) {
  final isSecondSectionVisible = context.knobs.boolean(
    label: 'Second section visible',
    initialValue: true,
  );
  return CustomScrollView(
    slivers: [
      PinnedHeaderSliver(
        child: ColoredBox(
          color: context.colors.background,
          child: const Padding(
            padding: EdgeInsetsDirectional.all(AppSpacing.screenMargin),
            child: IconTile(
              icon: Symbols.search_rounded,
              size: IconTileSize.medium,
            ),
          ),
        ),
      ),
      const _Section(icon: Symbols.shopping_cart_rounded),
      _Section(
        icon: Symbols.local_cafe_rounded,
        isVisible: isSecondSectionVisible,
      ),
      const _Section(icon: Symbols.home_rounded),
    ],
  );
}

class _Section extends StatelessWidget {
  const _Section({required this.icon, this.isVisible = true});

  final IconData icon;
  final bool isVisible;

  @override
  Widget build(BuildContext context) => StickySection(
    isVisible: isVisible,
    header: Row(
      children: [
        IconTile(icon: icon),
        const SizedBox(width: AppSpacing.space12),
        const CountBadge(count: _rowCount),
      ],
    ),
    body: CardSliver(
      variant: CardSliverVariant.elevated,
      sliver: SliverList.builder(
        itemCount: _rowCount,
        itemBuilder: (context, index) =>
            NumberedRow(number: index + 1, showDivider: index > 0),
      ),
    ),
  );
}
