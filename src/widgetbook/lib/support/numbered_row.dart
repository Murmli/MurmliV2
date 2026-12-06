import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';

class NumberedRow extends StatelessWidget {
  const NumberedRow({
    required this.number,
    this.showDivider = true,
    this.onTap,
    super.key,
  });

  final int number;
  final bool showDivider;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (showDivider) const Divider(height: 1),
      InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: AppSpacing.space16,
            vertical: AppSpacing.space12,
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text('$number'),
          ),
        ),
      ),
    ],
  );
}
