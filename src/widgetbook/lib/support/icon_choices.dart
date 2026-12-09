import 'package:material_ui/material_ui.dart';

const iconChoices = <String, IconData>{
  'settings': Icons.settings,
  'shopping_cart': Icons.shopping_cart,
  'local_fire_department': Icons.local_fire_department,
  'calendar_month': Icons.calendar_month,
  'mic': Icons.mic,
  'favorite': Icons.favorite,
};

String iconChoiceLabel(IconData icon) =>
    iconChoices.entries.firstWhere((entry) => entry.value == icon).key;
