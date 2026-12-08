import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';

const _fieldHeight = 56.0;
const _labelGap = 6.0;
const _borderWidth = 1.0;
const _startPadding = 8.0;
const _startPaddingWithoutLeading = 16.0;
const _endPadding = 12.0;
const _chevronSize = 18.0;

class SelectField extends StatelessWidget {
  const SelectField({
    required this.label,
    required this.value,
    required this.onTap,
    this.leading,
    super.key,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = TextTheme.of(context);
    final borderRadius = BorderRadius.circular(AppRadius.medium);
    final leading = this.leading;
    return Semantics(
      container: true,
      button: true,
      label: label,
      value: value,
      onTap: onTap,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: _labelGap,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: AppSpacing.space4,
            ),
            child: Text(
              label,
              style: textTheme.labelLarge?.copyWith(
                color: colors.inkSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Material(
            color: colors.background,
            shape: RoundedRectangleBorder(
              borderRadius: borderRadius,
              side: BorderSide(color: colors.line, width: _borderWidth),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              borderRadius: borderRadius,
              child: SizedBox(
                height: _fieldHeight,
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: leading == null
                        ? _startPaddingWithoutLeading
                        : _startPadding,
                    end: _endPadding,
                  ),
                  child: Row(
                    spacing: AppSpacing.space12,
                    children: [
                      ?leading,
                      Expanded(
                        child: Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyMedium?.copyWith(
                            color: colors.ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.expand_more,
                        size: _chevronSize,
                        color: colors.inkSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
