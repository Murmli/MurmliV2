import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/views/categories/market_category_appearance.dart';
import 'package:app/app/features/shopping_list/views/categories/market_category_label.dart';
import 'package:app/app/ui_kit/components/count_badge.dart';
import 'package:app/app/ui_kit/components/ink_outset.dart';
import 'package:app/app/ui_kit/components/lists/list_entry.dart';
import 'package:app/app/ui_kit/components/round_icon_button.dart';
import 'package:app/app/ui_kit/components/tiles/category_tile.dart';
import 'package:app/app/ui_kit/foundations/app_motion.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/specimen_wrap.dart';
import 'package:murmli_widgetbook/support/demos/value_demo.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:murmli_widgetbook/support/icon_choices.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_list_names.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: ListEntry,
  path: '[Components]/Lists',
)
Widget defaultListEntry(BuildContext context) => Center(
  child: Material(
    type: MaterialType.transparency,
    child: Padding(
      padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
      child: ListEntry(
        variant: context.knobs.object.dropdown<ListEntryVariant>(
          label: 'Variant',
          options: ListEntryVariant.values,
          initialOption: ListEntryVariant.standard,
          labelBuilder: (variant) => variant.name,
        ),
        icon: context.knobs.object.dropdown<IconData>(
          label: 'Icon',
          options: iconChoices.values.toList(),
          initialOption: Symbols.settings_rounded,
          labelBuilder: iconChoiceLabel,
        ),
        title: context.knobs.string(
          label: 'Title',
          initialValue: context.t.settings.crashReporting.send,
        ),
        subtitle: context.knobs.string(
          label: 'Subtitle',
          initialValue: context.t.settings.crashReporting.description,
        ),
        onTap: () {},
      ),
    ),
  ),
);

@widgetbook.UseCase(
  name: 'Standard states',
  type: ListEntry,
  path: '[Components]/Lists',
)
Widget standardStatesListEntry(BuildContext context) =>
    _statesPage(context, ListEntryVariant.standard);

@widgetbook.UseCase(
  name: 'Menu states',
  type: ListEntry,
  path: '[Components]/Lists',
)
Widget menuStatesListEntry(BuildContext context) =>
    _statesPage(context, ListEntryVariant.menu);

Widget _statesPage(BuildContext context, ListEntryVariant variant) =>
    FoundationPage(
      groups: [
        GroupCard(
          title: variant.name[0].toUpperCase() + variant.name.substring(1),
          child: SpecimenWrap(children: _stateCells(context, variant)),
        ),
      ],
    );

List<Widget> _stateCells(BuildContext context, ListEntryVariant variant) {
  final translations = context.t.settings;
  return [
    _StateEntry(
      label: 'Tappable',
      child: ListEntry(
        variant: variant,
        icon: Symbols.translate_rounded,
        title: translations.language.german,
        onTap: () {},
      ),
    ),
    _StateEntry(
      label: 'Selected',
      child: ListEntry(
        variant: variant,
        icon: Symbols.translate_rounded,
        title: translations.language.english,
        isSelected: true,
        onTap: () {},
      ),
    ),
    _StateEntry(
      label: 'Selected with trailing button',
      child: ListEntry(
        variant: variant,
        icon: Symbols.list_alt_rounded,
        title: sampleListName,
        isSelected: true,
        trailing: RoundIconButton(
          icon: Symbols.edit_rounded,
          tooltip: context.t.shoppingList.lists.renameList(
            name: sampleListName,
          ),
          variant: RoundIconButtonVariant.plain,
          onPressed: () {},
        ),
        onTap: () {},
      ),
    ),
    _StateEntry(
      label: 'With category tile',
      child: ListEntry(
        variant: variant,
        leading: CategoryTile(
          family: MarketCategory.vegetables.tileFamily,
          iconAsset: MarketCategory.vegetables.iconAsset,
          size: CategoryTileSize.alternative,
        ),
        title: marketCategoryLabel(context.t, MarketCategory.vegetables),
        isSelected: true,
        onTap: () {},
      ),
    ),
    _StateEntry(
      label: 'Static with trailing',
      child: ListEntry(
        variant: variant,
        icon: Symbols.info_rounded,
        title: translations.about.version,
        trailing: Text(translations.about.versionUnavailable),
      ),
    ),
    _StateEntry(
      label: 'With subtitle',
      child: ListEntry(
        variant: variant,
        icon: Symbols.privacy_tip_rounded,
        title: translations.crashReporting.send,
        subtitle: translations.crashReporting.description,
        onTap: () {},
      ),
    ),
    _StateEntry(
      label: 'With count badge',
      child: ListEntry(
        variant: variant,
        icon: Symbols.description_rounded,
        title: translations.about.licenses,
        trailing: const CountBadge(count: 3),
        semanticsValue: '3',
        onTap: () {},
      ),
    ),
    _StateEntry(
      label: 'With hint',
      child: ListEntry(
        variant: variant,
        icon: Symbols.description_rounded,
        title: translations.about.licenses,
        trailing: Text(context.t.home.comingSoon),
      ),
    ),
    _StateEntry(
      label: 'Disabled',
      child: ListEntry(
        variant: variant,
        icon: Symbols.logout_rounded,
        title: translations.account.signOut,
        isEnabled: false,
        onTap: () {},
      ),
    ),
    _StateEntry(
      label: 'Destructive',
      child: ListEntry(
        variant: variant,
        icon: Symbols.delete_rounded,
        title: translations.account.deleteAccount,
        isDestructive: true,
        onTap: () {},
      ),
    ),
    _StateEntry(
      label: 'Expandable',
      child: ValueDemo<bool>(
        key: ValueKey('expandableListEntry ${variant.name}'),
        initialValue: false,
        builder: (context, isExpanded, onChanged) => ListEntry(
          variant: variant,
          icon: Symbols.check_circle_rounded,
          title: context.t.settings.about.licenses,
          isExpanded: isExpanded,
          trailing: AnimatedRotation(
            turns: isExpanded ? 0.5 : 0,
            duration: AppMotion.short(context),
            child: const Icon(Symbols.expand_more_rounded),
          ),
          onTap: () => onChanged(!isExpanded),
        ),
      ),
    ),
  ];
}

class _StateEntry extends StatelessWidget {
  const _StateEntry({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: Padding(
      padding: InkOutset.contentPadding,
      child: StateCell(label: label, width: stateCellWidth, child: child),
    ),
  );
}
