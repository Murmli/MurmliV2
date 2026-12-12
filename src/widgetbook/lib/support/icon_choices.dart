import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:material_ui/material_ui.dart';

const iconChoices = <String, IconData>{
  'settings': Symbols.settings_rounded,
  'shopping_cart': Symbols.shopping_cart_rounded,
  'local_fire_department': Symbols.local_fire_department_rounded,
  'calendar_month': Symbols.calendar_month_rounded,
  'mic': Symbols.mic_rounded,
  'favorite': Symbols.favorite_rounded,
};

String iconChoiceLabel(IconData icon) =>
    iconChoices.entries.firstWhere((entry) => entry.value == icon).key;
