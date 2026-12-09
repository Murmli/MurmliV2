import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../foundations/app_motion.dart';

class RenderScrollAwayHeader extends RenderSliverSingleBoxAdapter {
  RenderScrollAwayHeader({required this._vsync, required this.snapDuration});

  AnimationController? _snapController;
  late Animation<double> _snapAnimation;
  double? _lastScrollOffset;
  double _hiddenExtent = 0;
  double _revealDistance = 0;

  TickerProvider _vsync;
  set vsync(TickerProvider value) {
    if (value == _vsync) {
      return;
    }
    _vsync = value;
    _snapController?.resync(value);
  }

  Duration snapDuration;

  double get childExtent => child?.size.height ?? 0;

  void updateSnap(ScrollPosition position) {
    if (position.isScrollingNotifier.value) {
      _snapController?.stop();
      return;
    }
    final extent = childExtent;
    if (_hiddenExtent <= 0 || _hiddenExtent >= extent) {
      return;
    }
    final snapsIn = position.userScrollDirection == ScrollDirection.forward;
    final controller = _snapController ??= AnimationController(vsync: _vsync)
      ..addListener(_applySnapStep);
    controller.duration = snapDuration;
    _snapAnimation = controller.drive(
      Tween<double>(begin: _hiddenExtent, end: snapsIn ? 0 : extent).chain(
        CurveTween(curve: snapsIn ? AppMotion.curve : AppMotion.reverseCurve),
      ),
    );
    controller.forward(from: 0);
  }

  void _applySnapStep() {
    if (_hiddenExtent != _snapAnimation.value) {
      _hiddenExtent = _snapAnimation.value;
      markNeedsLayout();
    }
  }

  @override
  void detach() {
    _snapController?.dispose();
    _snapController = null;
    super.detach();
  }

  @override
  void performLayout() {
    assert(constraints.axisDirection == AxisDirection.down);
    child?.layout(constraints.asBoxConstraints(), parentUsesSize: true);
    final extent = childExtent;
    final scrollOffset = constraints.scrollOffset;
    final lastScrollOffset = _lastScrollOffset;
    if (lastScrollOffset == null) {
      _hiddenExtent = scrollOffset;
    } else {
      final delta = lastScrollOffset - scrollOffset;
      if (delta < 0) {
        _hiddenExtent -= delta;
        _revealDistance = 0;
      } else if (delta > 0 &&
          constraints.userScrollDirection == ScrollDirection.forward) {
        _slideIn(delta, extent);
      }
    }
    _hiddenExtent = clampDouble(
      _hiddenExtent,
      0,
      math.min(extent, scrollOffset),
    );
    if (_hiddenExtent < extent) {
      _revealDistance = 0;
    }
    final paintExtent = extent - _hiddenExtent;
    geometry = SliverGeometry(
      paintOrigin: math.min(constraints.overlap, 0),
      scrollExtent: extent,
      paintExtent: clampDouble(
        paintExtent,
        0,
        constraints.remainingPaintExtent,
      ),
      layoutExtent: clampDouble(
        extent - scrollOffset,
        0,
        constraints.remainingPaintExtent,
      ),
      maxPaintExtent: extent,
      hasVisualOverflow: true,
    );
    _lastScrollOffset = scrollOffset;
  }

  void _slideIn(double delta, double extent) {
    var remaining = delta;
    if (_hiddenExtent >= extent) {
      final counted = math.min(remaining, extent - _revealDistance);
      _revealDistance += counted;
      remaining -= counted;
    }
    _hiddenExtent -= remaining;
  }

  @override
  double childMainAxisPosition(covariant RenderBox child) =>
      geometry == null ? 0 : math.min(0, geometry!.paintExtent - childExtent);

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    applyPaintTransformForBoxChild(child as RenderBox, transform);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child != null && geometry!.visible) {
      context.paintChild(
        child,
        offset + Offset(0, childMainAxisPosition(child)),
      );
    }
  }
}
