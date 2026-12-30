import 'package:material_ui/material_ui.dart';

import '../foundations/app_spacing.dart';

/// Needs a [Material] ancestor for the ink response.
class TapTarget extends StatelessWidget {
  const TapTarget({
    required this.semanticLabel,
    required this.onTap,
    required this.child,
    this.semanticHint,
    super.key,
  });

  /// Replaces the semantics of [child].
  final String semanticLabel;
  final String? semanticHint;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: semanticLabel,
    hint: semanticHint,
    button: true,
    onTap: onTap,
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.small),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: kMinInteractiveDimension,
          minHeight: kMinInteractiveDimension,
        ),
        child: Center(widthFactor: 1, heightFactor: 1, child: child),
      ),
    ),
  );
}
