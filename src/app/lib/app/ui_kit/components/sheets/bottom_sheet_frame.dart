import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../foundations/app_motion.dart';
import '../../foundations/app_spacing.dart';
import '../../foundations/app_typography.dart';
import '../../foundations/themes/buttons/compact_filled_button_theme.dart';
import '../../foundations/themes/buttons/compact_outlined_button_theme.dart';
import 'overlay_route_settings.dart';

enum BottomSheetHeight {
  fitContent(maxHeightFactor: 1),
  capped(maxHeightFactor: 0.6),
  expanded(maxHeightFactor: 1, fillsAvailableHeight: true);

  const BottomSheetHeight({
    required this.maxHeightFactor,
    this.fillsAvailableHeight = false,
  });

  final double maxHeightFactor;
  final bool fillsAvailableHeight;
}

class BottomSheetFrame extends StatelessWidget {
  const BottomSheetFrame({
    required this.child,
    this.title,
    this.header,
    this.trailing,
    this.actions,
    this.height = BottomSheetHeight.fitContent,
    super.key,
  }) : assert(
         title == null || header == null,
         'title and header are mutually exclusive',
       );

  // Board "Sheet 20 20 34": keeps content clear of the home gesture zone.
  static const double _homeGestureZoneInset = 34;

  final String? title;
  final Widget? header;
  final Widget? trailing;
  final Widget child;
  final Widget? actions;
  final BottomSheetHeight height;

  @override
  Widget build(BuildContext context) {
    final title = this.title;
    final header = this.header;
    final trailing = this.trailing;
    final actions = this.actions;
    final windowHeight = MediaQuery.sizeOf(context).height;
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final headContent = header ?? (title == null ? null : _Title(title));
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableHeight = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : windowHeight;
        final maxHeight = min(
          availableHeight,
          height.maxHeightFactor * windowHeight,
        );
        final sheet = ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: height.fillsAvailableHeight ? maxHeight : 0,
            maxHeight: maxHeight,
          ),
          child: Semantics(
            scopesRoute: true,
            namesRoute: true,
            explicitChildNodes: true,
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                start: AppSpacing.screenMargin,
                end: AppSpacing.screenMargin,
                bottom: _homeGestureZoneInset + keyboardInset,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (headContent != null || trailing != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        top: AppSpacing.space8,
                        bottom: AppSpacing.space4,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(child: headContent ?? const SizedBox()),
                          ?trailing,
                        ],
                      ),
                    ),
                  Flexible(
                    fit: height.fillsAvailableHeight
                        ? FlexFit.tight
                        : FlexFit.loose,
                    child: SingleChildScrollView(child: child),
                  ),
                  if (actions != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        top: AppSpacing.space20,
                      ),
                      child: FilledButtonTheme(
                        data: buildCompactFilledButtonTheme(context),
                        child: OutlinedButtonTheme(
                          data: buildCompactOutlinedButtonTheme(context),
                          child: actions,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
        final duration = AppMotion.medium(context);
        // AnimatedSize mutates its own layout when a zero duration meets a size change.
        return duration == Duration.zero
            ? sheet
            : AnimatedSize(
                duration: duration,
                curve: AppMotion.curve,
                alignment: AlignmentDirectional.bottomCenter,
                child: sheet,
              );
      },
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      title,
      style: AppTypography.dialogTitle,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    ),
  );
}

Future<T?> showAppBottomSheet<T>(
  BuildContext context, {
  required Widget Function(BuildContext context, ValueChanged<T?> close)
  builder,
  RouteSettings? routeSettings,
}) {
  var isClosed = false;
  return showModalBottomSheet<T>(
    context: context,
    routeSettings: overlayRouteSettings(context, routeSettings),
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => builder(sheetContext, (value) {
      // A double tap or a rebuild must never pop the route below the sheet.
      if (isClosed ||
          !sheetContext.mounted ||
          !(ModalRoute.of(sheetContext)?.isCurrent ?? false)) {
        return;
      }
      isClosed = true;
      Navigator.of(sheetContext).pop(value);
    }),
  );
}
