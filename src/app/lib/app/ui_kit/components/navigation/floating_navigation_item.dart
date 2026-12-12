import 'package:material_ui/material_ui.dart';

enum FloatingNavigationItemVariant { standard, prominent }

class FloatingNavigationItem {
  const FloatingNavigationItem({
    required this.icon,
    required this.label,
    this.variant = FloatingNavigationItemVariant.standard,
  });

  final IconData icon;
  final String label;
  final FloatingNavigationItemVariant variant;
}
