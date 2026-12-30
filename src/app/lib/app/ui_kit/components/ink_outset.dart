import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../foundations/app_spacing.dart';

/// Lets the ink of a tap surface reach past the edge on which its content
/// stands in line with titles and dividers. The child draws the ink and pads
/// its content with [contentPadding] inside it.
///
/// A [Material] or clip around it has to leave room for the surplus. Touches
/// on the surplus itself do not reach the child.
class InkOutset extends SingleChildRenderObjectWidget {
  const InkOutset({required Widget super.child, super.key});

  static const contentPadding = EdgeInsetsDirectional.symmetric(
    horizontal: AppSpacing.space8,
  );

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderInkOutset();
}

class _RenderInkOutset extends RenderShiftedBox {
  _RenderInkOutset() : super(null);

  static const double _outset = AppSpacing.space8;
  static const double _surplus = 2 * _outset;

  BoxConstraints _widen(BoxConstraints constraints) => constraints.copyWith(
    minWidth: constraints.minWidth + _surplus,
    maxWidth: constraints.maxWidth + _surplus,
  );

  Size _sizeAround(Size childSize, BoxConstraints constraints) =>
      constraints.constrain(Size(childSize.width - _surplus, childSize.height));

  double _withoutSurplus(double childWidth) => max(0, childWidth - _surplus);

  @override
  double computeMinIntrinsicWidth(double height) =>
      _withoutSurplus(super.computeMinIntrinsicWidth(height));

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _withoutSurplus(super.computeMaxIntrinsicWidth(height));

  @override
  double computeMinIntrinsicHeight(double width) =>
      super.computeMinIntrinsicHeight(width + _surplus);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      super.computeMaxIntrinsicHeight(width + _surplus);

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = this.child;
    return child == null
        ? constraints.smallest
        : _sizeAround(child.getDryLayout(_widen(constraints)), constraints);
  }

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) => child?.getDryBaseline(_widen(constraints), baseline);

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(_widen(constraints), parentUsesSize: true);
    (child.parentData! as BoxParentData).offset = const Offset(-_outset, 0);
    size = _sizeAround(child.size, constraints);
  }
}
