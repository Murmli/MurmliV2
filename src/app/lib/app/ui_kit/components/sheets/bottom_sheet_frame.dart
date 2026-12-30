import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../foundations/app_motion.dart';
import '../../foundations/app_spacing.dart';
import '../../foundations/app_typography.dart';
import '../../foundations/themes/buttons/compact_filled_button_theme.dart';
import '../../foundations/themes/buttons/compact_outlined_button_theme.dart';
import 'close_overlay_once.dart';
import 'overlay_route_settings.dart';
import 'render_content_above_actions.dart';

enum BottomSheetHeight {
  fitContent(maxHeightFactor: 1),
  capped(maxHeightFactor: 0.6);

  const BottomSheetHeight({required this.maxHeightFactor});

  final double maxHeightFactor;
}

class BottomSheetFrame extends StatelessWidget {
  const BottomSheetFrame({
    required this.child,
    this.title,
    this.header,
    this.actions,
    this.height = BottomSheetHeight.fitContent,
    super.key,
  }) : assert(
         title == null || header == null,
         'title and header are mutually exclusive',
       );

  // Board "Sheet 20 20 34": keeps content clear of the home gesture zone.
  static const double _homeGestureZoneInset = 34;

  /// Room for title, actions and a keyboard in a low window, such as a phone
  /// in landscape.
  static const double _minimumHeightCap = 340;

  final String? title;
  final Widget? header;
  final Widget child;
  final Widget? actions;
  final BottomSheetHeight height;

  @override
  Widget build(BuildContext context) {
    final title = this.title;
    final header = this.header;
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
          max(height.maxHeightFactor * windowHeight, _minimumHeightCap),
        );
        final sheet = ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Semantics(
            scopesRoute: true,
            namesRoute: true,
            explicitChildNodes: true,
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                bottom: _homeGestureZoneInset + keyboardInset,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (headContent != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(
                        start: AppSpacing.screenMargin,
                        top: AppSpacing.space8,
                        end: AppSpacing.screenMargin,
                        bottom: AppSpacing.space4,
                      ),
                      child: headContent,
                    ),
                  Flexible(
                    child: actions == null
                        ? _ScrollingContent(child)
                        : LayoutBuilder(
                            builder: (context, constraints) =>
                                SingleChildScrollView(
                                  child: _ContentAboveActions(
                                    availableHeight: constraints.maxHeight,
                                    content: _ScrollingContent(child),
                                    actions: _Actions(actions),
                                  ),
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

class _ScrollingContent extends StatelessWidget {
  const _ScrollingContent(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    // Clips ink to its own bounds: outside of the scroll view the ink of a row
    // would outlast the row, inside of the padding it would cut InkOutset.
    child: Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: AppSpacing.screenMargin,
        ),
        child: child,
      ),
    ),
  );
}

class _Actions extends StatelessWidget {
  const _Actions(this.actions);

  final Widget actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(
      start: AppSpacing.screenMargin,
      top: AppSpacing.space20,
      end: AppSpacing.screenMargin,
    ),
    child: FilledButtonTheme(
      data: buildCompactFilledButtonTheme(context),
      child: OutlinedButtonTheme(
        data: buildCompactOutlinedButtonTheme(context),
        child: actions,
      ),
    ),
  );
}

class _ContentAboveActions extends MultiChildRenderObjectWidget {
  _ContentAboveActions({
    required this.availableHeight,
    required Widget content,
    required Widget actions,
  }) : super(children: [content, actions]);

  final double availableHeight;

  @override
  RenderContentAboveActions createRenderObject(BuildContext context) =>
      RenderContentAboveActions(availableHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderContentAboveActions renderObject,
  ) => renderObject.availableHeight = availableHeight;
}

Future<T?> showAppBottomSheet<T>(
  BuildContext context, {
  required Widget Function(BuildContext context, ValueChanged<T?> close)
  builder,
  RouteSettings? routeSettings,
}) {
  final close = closeOverlayOnce<T>();
  return showModalBottomSheet<T>(
    context: context,
    routeSettings: overlayRouteSettings(context, routeSettings),
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) =>
        builder(sheetContext, (value) => close(sheetContext, value)),
  );
}
