import 'dart:async';

import 'package:app/app/ui_kit/components/sheets/bottom_sheet_frame.dart';
import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';

class SheetPreview extends StatelessWidget {
  const SheetPreview({required this.builder, super.key});

  static const double _handleWidth = 36;
  static const double _handleHeight = 4;

  final Widget Function(BuildContext context, ValueChanged<Object?> close)
  builder;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextButton(
          onPressed: () =>
              unawaited(showAppBottomSheet<Object?>(context, builder: builder)),
          child: const Text('Open as sheet'),
        ),
        Flexible(
          child: Material(
            color: colors.surface,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(AppRadius.featureCard),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ExcludeSemantics(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(
                        top: AppSpacing.space12,
                      ),
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          color: colors.line,
                          shape: const StadiumBorder(),
                        ),
                        child: const SizedBox(
                          width: _handleWidth,
                          height: _handleHeight,
                        ),
                      ),
                    ),
                  ),
                ),
                Flexible(child: builder(context, (_) {})),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
