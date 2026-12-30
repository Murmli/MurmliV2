import 'package:material_ui/material_ui.dart';

import '../../../ui_kit/components/lists/list_entry.dart';
import '../../../ui_kit/foundations/app_typography.dart';

/// A row with an amount of credits at its end, read as one text. Needs a
/// [Material] ancestor.
class CreditEntry extends StatelessWidget {
  const CreditEntry({
    required this.icon,
    required this.title,
    required this.amount,
    required this.spokenAmount,
    this.subtitle,
    super.key,
  });

  final IconData icon;
  final String title;
  final String amount;

  /// Says in words what the sign of [amount] shows.
  final String spokenAmount;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    final isStacked =
        MediaQuery.textScalerOf(context).scale(1) >=
        AppTypography.stackedRowTextScale;
    return Semantics(
      container: true,
      label: [title, spokenAmount, ?subtitle].join(', '),
      excludeSemantics: true,
      child: ListEntry(
        icon: icon,
        title: title,
        subtitle: isStacked ? [amount, ?subtitle].join('\n') : subtitle,
        trailing: isStacked
            ? null
            : Text(amount, style: TextTheme.of(context).titleMedium),
      ),
    );
  }
}
