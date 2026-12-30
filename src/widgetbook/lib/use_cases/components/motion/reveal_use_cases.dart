import 'package:app/app/ui_kit/components/icon_tile.dart';
import 'package:app/app/ui_kit/components/motion/reveal.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/value_demo.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _visibilityToggle({
  required Key key,
  required Widget Function(bool isVisible) builder,
}) => ValueDemo<bool>(
  key: key,
  initialValue: true,
  builder: (context, isVisible, onChanged) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => onChanged(!isVisible),
    child: builder(isVisible),
  ),
);

@widgetbook.UseCase(name: 'Default', type: Reveal, path: '[Components]/Motion')
Widget defaultReveal(BuildContext context) => _visibilityToggle(
  key: const ValueKey('defaultReveal'),
  builder: (isVisible) => Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(),
        Reveal(
          isVisible: isVisible,
          child: const Padding(
            padding: EdgeInsetsDirectional.symmetric(
              vertical: AppSpacing.space12,
            ),
            child: IconTile(icon: Symbols.shopping_cart_rounded),
          ),
        ),
        const Divider(),
      ],
    ),
  ),
);
