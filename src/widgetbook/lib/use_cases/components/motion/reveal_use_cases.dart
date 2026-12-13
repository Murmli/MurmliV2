import 'package:app/app/ui_kit/components/count_badge.dart';
import 'package:app/app/ui_kit/components/icon_tile.dart';
import 'package:app/app/ui_kit/components/motion/reveal.dart';
import 'package:app/app/ui_kit/components/motion/reveal_transition.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

class _VisibilityToggleDemo extends StatefulWidget {
  const _VisibilityToggleDemo({required this.builder});

  final Widget Function(bool isVisible) builder;

  @override
  State<_VisibilityToggleDemo> createState() => _VisibilityToggleDemoState();
}

class _VisibilityToggleDemoState extends State<_VisibilityToggleDemo> {
  bool _isVisible = true;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => setState(() => _isVisible = !_isVisible),
    child: widget.builder(_isVisible),
  );
}

@widgetbook.UseCase(name: 'Default', type: Reveal, path: '[Components]/Motion')
Widget defaultReveal(BuildContext context) => _VisibilityToggleDemo(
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

@widgetbook.UseCase(
  name: 'Horizontal',
  type: Reveal,
  path: '[Components]/Motion',
)
Widget horizontalReveal(BuildContext context) => _VisibilityToggleDemo(
  builder: (isVisible) => Align(
    alignment: AlignmentDirectional.topStart,
    child: Padding(
      padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
      child: IntrinsicHeight(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const VerticalDivider(),
            Reveal(
              isVisible: isVisible,
              axis: RevealAxis.horizontal,
              child: const Padding(
                padding: EdgeInsetsDirectional.symmetric(
                  horizontal: AppSpacing.space12,
                ),
                child: CountBadge(count: 12),
              ),
            ),
            const VerticalDivider(),
          ],
        ),
      ),
    ),
  ),
);
