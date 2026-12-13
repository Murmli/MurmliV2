import 'package:material_ui/material_ui.dart';

enum FloatingNavigationItemVariant { standard, prominent }

class FloatingNavigationItem {
  const FloatingNavigationItem({
    required this.icon,
    required this.label,
    this.variant = FloatingNavigationItemVariant.standard,
    this.backToTopHint,
  });

  final IconData icon;
  final String label;
  final FloatingNavigationItemVariant variant;

  /// Shows an up arrow badge at the icon and becomes the semantics hint;
  /// tapping the selected item then is meant to scroll its content back to
  /// the top.
  final String? backToTopHint;
}
