import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/people/person_circle.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../models/sharing/members/shopping_list_member.dart';
import '../sharing/members/shopping_list_member_color.dart';
import 'last_change_label.dart';

/// The quantity of a row, whose area checks the item off, and before it the
/// circle of the person who changed the item last, which belongs to the row.
class ShoppingItemAmount extends StatelessWidget {
  const ShoppingItemAmount({
    required this.quantity,
    required this.isChecked,
    required this.isStacked,
    required this.lastChangedBy,
    required this.onQuantityTap,
    super.key,
  });

  final String? quantity;
  final bool isChecked;

  /// Whether it stands below the name instead of at the end of the row.
  final bool isStacked;
  final ShoppingListMember? lastChangedBy;
  final VoidCallback onQuantityTap;

  @override
  Widget build(BuildContext context) {
    final quantity = this.quantity;
    final person = lastChangedBy;
    final quantityTarget = isStacked && quantity == null
        ? null
        : _QuantityTarget(
            quantity: quantity,
            isChecked: isChecked,
            alignment: isStacked
                ? AlignmentDirectional.centerStart
                : AlignmentDirectional.centerEnd,
            onTap: onQuantityTap,
          );
    if (person == null) {
      return quantityTarget ?? const SizedBox.shrink();
    }
    return Semantics(
      label: [?quantity, lastChangedByLabel(context.t, person)].join('\n'),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.space8,
        children: [
          PersonCircle(
            name: person.name,
            color: shoppingListMemberColor(person),
          ),
          if (quantityTarget != null) Flexible(child: quantityTarget),
        ],
      ),
    );
  }
}

class _QuantityTarget extends StatelessWidget {
  const _QuantityTarget({
    required this.quantity,
    required this.isChecked,
    required this.alignment,
    required this.onTap,
  });

  final String? quantity;
  final bool isChecked;
  final AlignmentDirectional alignment;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final quantity = this.quantity;
    final colors = context.colors;
    // Not a button of its own for screen readers: the quantity stays in the
    // row's label and the check target names the same action.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: kMinInteractiveDimension,
          minHeight: kMinInteractiveDimension,
        ),
        child: Align(
          alignment: alignment,
          widthFactor: 1,
          heightFactor: 1,
          child: quantity == null
              ? null
              : Text(
                  quantity,
                  style: TextTheme.of(context).labelLarge?.copyWith(
                    color: isChecked ? colors.inkTertiary : colors.inkSecondary,
                  ),
                ),
        ),
      ),
    );
  }
}
