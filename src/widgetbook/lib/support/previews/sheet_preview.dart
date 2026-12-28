import 'dart:async';

import 'package:app/app/ui_kit/components/sheets/bottom_sheet_frame.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';

class SheetPreview extends StatelessWidget {
  const SheetPreview({required this.builder, super.key});

  final Widget Function(BuildContext context, ValueChanged<Object?> close)
  builder;

  @override
  Widget build(BuildContext context) {
    final sheetTheme = Theme.of(context).bottomSheetTheme;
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
            color: sheetTheme.backgroundColor,
            shape: sheetTheme.shape,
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
                          color: sheetTheme.dragHandleColor,
                          shape: const StadiumBorder(),
                        ),
                        child: SizedBox.fromSize(
                          size: sheetTheme.dragHandleSize,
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
