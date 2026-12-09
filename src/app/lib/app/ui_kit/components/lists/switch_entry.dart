import 'package:material_ui/material_ui.dart';

import '../icon_tile.dart';

/// Needs a [Material] ancestor, like the [SwitchListTile] it draws.
class SwitchEntry extends StatelessWidget {
  const SwitchEntry({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    return SwitchListTile(
      secondary: IconTile(icon: icon),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      value: value,
      onChanged: onChanged,
    );
  }
}
