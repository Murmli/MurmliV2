import 'package:flutter/rendering.dart';

class _ContentAboveActionsParentData
    extends ContainerBoxParentData<RenderBox> {}

/// Limits the content to the height that the actions leave, so they stay in
/// view. Where that is too little, the content takes its full height and both
/// scroll together in the scroll view around them.
class RenderContentAboveActions extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ContentAboveActionsParentData>,
        RenderBoxContainerDefaultsMixin<
          RenderBox,
          _ContentAboveActionsParentData
        > {
  RenderContentAboveActions(this._availableHeight);

  /// Two rows of the smallest touch target.
  static const _minimumContentHeight = 96.0;

  double _availableHeight;

  set availableHeight(double value) {
    if (value != _availableHeight) {
      _availableHeight = value;
      markNeedsLayout();
    }
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ContentAboveActionsParentData) {
      child.parentData = _ContentAboveActionsParentData();
    }
  }

  @override
  void performLayout() {
    final content = firstChild!;
    final actions = lastChild!;
    final fullHeight = BoxConstraints.tightFor(width: constraints.maxWidth);
    actions.layout(fullHeight, parentUsesSize: true);
    final contentHeight = _availableHeight - actions.size.height;
    content.layout(
      contentHeight < _minimumContentHeight
          ? fullHeight
          : fullHeight.copyWith(maxHeight: contentHeight),
      parentUsesSize: true,
    );
    (actions.parentData! as _ContentAboveActionsParentData).offset = Offset(
      0,
      content.size.height,
    );
    size = constraints.constrain(
      Size(constraints.maxWidth, content.size.height + actions.size.height),
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}
