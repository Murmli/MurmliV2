import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/lists/record_markers.dart';
import '../../../../ui_kit/components/people/person_circle.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../models/sharing/members/shopping_list_member.dart';
import '../sharing/members/shopping_list_member_color.dart';
import 'last_change_label.dart';
import 'shopping_item_markers.dart';

/// The quantity of a row and before it the circle of the person who changed the
/// item last and the markers of the item. Their area checks the item off, only
/// circle and markers without a quantity below the name belong to the row.
class ShoppingItemAmount extends StatelessWidget {
  const ShoppingItemAmount({
    required this.quantity,
    required this.isChecked,
    required this.isStacked,
    required this.lastChangedBy,
    required this.markers,
    required this.onTap,
    super.key,
  });

  static const double rowEndInset = AppSpacing.space16;

  final String? quantity;
  final bool isChecked;

  /// Whether it stands below the name instead of at the end of the row.
  final bool isStacked;
  final ShoppingListMember? lastChangedBy;
  final Set<RecordMarker> markers;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final quantity = this.quantity;
    final person = lastChangedBy;
    final colors = context.colors;
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.space8,
      children: [
        if (person != null)
          PersonCircle(
            name: person.name,
            color: shoppingListMemberColor(person),
            size: PersonCircleSize.small,
          ),
        if (markers.isNotEmpty) RecordMarkers(markers: markers),
        if (quantity != null)
          Flexible(
            child: Text(
              quantity,
              style: TextTheme.of(context).labelLarge?.copyWith(
                color: isChecked ? colors.inkTertiary : colors.inkSecondary,
              ),
            ),
          ),
      ],
    );
    final amount = isStacked && quantity == null
        ? content
        : _CheckTarget(isStacked: isStacked, onTap: onTap, child: content);
    if (person == null && markers.isEmpty) {
      return amount;
    }
    return Semantics(
      label: [
        ?quantity,
        if (person != null) lastChangedByLabel(context.t, person),
        for (final marker in RecordMarker.values)
          if (markers.contains(marker))
            recordMarkerText(context.t, marker).label,
      ].join('\n'),
      excludeSemantics: true,
      child: amount,
    );
  }
}

class _CheckTarget extends StatelessWidget {
  const _CheckTarget({
    required this.isStacked,
    required this.onTap,
    required this.child,
  });

  final bool isStacked;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Not a button of its own for screen readers: the quantity stays in the
    // row's label and the check target names the same action.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsetsDirectional.only(
          end: isStacked ? 0 : ShoppingItemAmount.rowEndInset,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: kMinInteractiveDimension,
            minHeight: kMinInteractiveDimension,
          ),
          child: Align(
            alignment: isStacked
                ? AlignmentDirectional.centerStart
                : AlignmentDirectional.centerEnd,
            widthFactor: 1,
            heightFactor: 1,
            child: child,
          ),
        ),
      ),
    );
  }
}
