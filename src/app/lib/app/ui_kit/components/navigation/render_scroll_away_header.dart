import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../foundations/app_motion.dart';

enum ScrollAwayHeaderPart { top, pinned, bottom }

class RenderScrollAwayHeader extends RenderSliver
    with
        SlottedContainerRenderObjectMixin<ScrollAwayHeaderPart, RenderBox>,
        RenderSliverHelpers {
  RenderScrollAwayHeader({required this._vsync, required this.snapDuration});

  AnimationController? _snapController;
  late Animation<double> _snapAnimation;
  double? _lastScrollOffset;
  double _topExtent = 0;
  double _pinnedExtent = 0;
  double _bottomExtent = 0;
  double _hiddenExtent = 0;
  double _revealDistance = 0;

  final TickerProvider _vsync;
  Duration snapDuration;

  ScrollAwayHeaderPart? _focusedPart;
  set focusedPart(ScrollAwayHeaderPart? value) {
    if (value == _focusedPart) {
      return;
    }
    _focusedPart = value;
    if (_hiddenExtent > _hiddenLimit) {
      _slideTo(_hiddenLimit);
    }
  }

  double get _scrollAwayExtent => _topExtent + _bottomExtent;

  double get _hiddenLimit => switch (_focusedPart) {
    ScrollAwayHeaderPart.top => 0,
    ScrollAwayHeaderPart.bottom => _topExtent,
    ScrollAwayHeaderPart.pinned || null => _scrollAwayExtent,
  };

  void updateSnap(ScrollPosition position) {
    if (position.isScrollingNotifier.value) {
      if (_hiddenExtent <= _hiddenLimit) {
        _snapController?.stop();
      }
      return;
    }
    // A mouse wheel and a screen reader end their scroll before the next
    // layout, which would no longer see its direction.
    _followScroll(math.max(0, position.pixels), position.userScrollDirection);
    if (_hiddenExtent > 0 && _hiddenExtent < _hiddenLimit) {
      _slideTo(
        position.userScrollDirection == ScrollDirection.forward
            ? 0
            : _hiddenLimit,
      );
    }
  }

  void _slideTo(double hiddenExtent) {
    final controller = _snapController ??= AnimationController(vsync: _vsync)
      ..addListener(_applySnapStep);
    controller.duration = snapDuration;
    _snapAnimation = controller.drive(
      Tween<double>(begin: _hiddenExtent, end: hiddenExtent).chain(
        CurveTween(
          curve: hiddenExtent < _hiddenExtent
              ? AppMotion.curve
              : AppMotion.reverseCurve,
        ),
      ),
    );
    controller.forward(from: 0);
  }

  void _applySnapStep() {
    if (_hiddenExtent != _snapAnimation.value) {
      _hideUpToLimit(_snapAnimation.value);
      markNeedsLayout();
    }
  }

  // A focus can arrive while more than its limit is hidden. Capping at the
  // limit alone would then skip the animation that brings the part back.
  void _hideUpToLimit(double extent) {
    _hiddenExtent = math.min(extent, math.max(_hiddenExtent, _hiddenLimit));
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
    final wasFullyHidden = _hiddenExtent >= _scrollAwayExtent;
    _topExtent = _layoutPart(ScrollAwayHeaderPart.top);
    _pinnedExtent = _layoutPart(ScrollAwayHeaderPart.pinned);
    _bottomExtent = _layoutPart(ScrollAwayHeaderPart.bottom);
    if (wasFullyHidden) {
      _hiddenExtent = _scrollAwayExtent;
    }
    final scrollOffset = constraints.scrollOffset;
    _followScroll(scrollOffset, constraints.userScrollDirection);
    final extent = _scrollAwayExtent + _pinnedExtent;
    // Above an open keyboard the focused part would end up behind it.
    if (_focusedPart == ScrollAwayHeaderPart.bottom &&
        constraints.remainingPaintExtent < extent + kMinInteractiveDimension) {
      _hiddenExtent = math.max(
        _hiddenExtent,
        math.min(_topExtent, scrollOffset),
      );
    }
    final shownExtent = extent - _hiddenExtent;
    final paintExtent = clampDouble(
      shownExtent,
      0,
      constraints.remainingPaintExtent - constraints.overlap,
    );
    geometry = SliverGeometry(
      scrollExtent: extent,
      paintOrigin: constraints.overlap,
      paintExtent: paintExtent,
      layoutExtent: math.min(
        clampDouble(extent - scrollOffset, 0, constraints.remainingPaintExtent),
        paintExtent,
      ),
      maxPaintExtent: extent,
      maxScrollObstructionExtent: shownExtent,
      cacheExtent: calculateCacheOffset(constraints, from: 0, to: extent),
      hasVisualOverflow: true,
    );
  }

  double _layoutPart(ScrollAwayHeaderPart part) {
    final child = childForSlot(part)!
      ..layout(constraints.asBoxConstraints(), parentUsesSize: true);
    return child.size.height;
  }

  void _followScroll(double scrollOffset, ScrollDirection direction) {
    final distanceTowardTop =
        (_lastScrollOffset ?? scrollOffset) - scrollOffset;
    _lastScrollOffset = scrollOffset;
    if (distanceTowardTop < 0) {
      _hideUpToLimit(_hiddenExtent - distanceTowardTop);
      _revealDistance = 0;
    } else if (distanceTowardTop > 0 && direction == ScrollDirection.forward) {
      final counted = _hiddenExtent < _hiddenLimit
          ? 0.0
          : math.min(distanceTowardTop, _topExtent - _revealDistance);
      _revealDistance += counted;
      _hiddenExtent -= distanceTowardTop - counted;
    }
    _hiddenExtent = clampDouble(
      _hiddenExtent,
      0,
      math.min(_scrollAwayExtent, scrollOffset),
    );
    if (_hiddenExtent < _hiddenLimit) {
      _revealDistance = 0;
    }
  }

  ScrollAwayHeaderPart _partOf(RenderBox child) => ScrollAwayHeaderPart.values
      .firstWhere((part) => childForSlot(part) == child);

  // The top part comes last: it never overlaps the pinned part, whose
  // background would cut off a shadow that reaches past it.
  List<RenderBox> get _shownChildrenInPaintOrder => [
    if (_hiddenExtent < _scrollAwayExtent)
      childForSlot(ScrollAwayHeaderPart.bottom)!,
    childForSlot(ScrollAwayHeaderPart.pinned)!,
    if (_hiddenExtent < _topExtent) childForSlot(ScrollAwayHeaderPart.top)!,
  ];

  @override
  double childMainAxisPosition(covariant RenderBox child) => switch (_partOf(
    child,
  )) {
    ScrollAwayHeaderPart.top => -math.min(_hiddenExtent, _topExtent),
    ScrollAwayHeaderPart.pinned => math.max(0, _topExtent - _hiddenExtent),
    ScrollAwayHeaderPart.bottom => _topExtent + _pinnedExtent - _hiddenExtent,
  };

  // Without it, focusing or typing in a part would scroll the list to its top.
  @override
  double childScrollOffset(covariant RenderBox child) =>
      switch (_partOf(child)) {
        ScrollAwayHeaderPart.top => 0,
        ScrollAwayHeaderPart.pinned => _topExtent,
        ScrollAwayHeaderPart.bottom => _topExtent + _pinnedExtent,
      };

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    applyPaintTransformForBoxChild(child as RenderBox, transform);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (geometry!.visible) {
      for (final child in _shownChildrenInPaintOrder) {
        context.paintChild(
          child,
          offset + Offset(0, childMainAxisPosition(child)),
        );
      }
    }
  }

  @override
  bool hitTestChildren(
    SliverHitTestResult result, {
    required double mainAxisPosition,
    required double crossAxisPosition,
  }) => _shownChildrenInPaintOrder.reversed.any(
    (child) => hitTestBoxChild(
      BoxHitTestResult.wrap(result),
      child,
      mainAxisPosition: mainAxisPosition,
      crossAxisPosition: crossAxisPosition,
    ),
  );

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) =>
      _shownChildrenInPaintOrder.forEach(visitor);

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    if (geometry case final geometry?
        when geometry.layoutExtent < geometry.scrollExtent) {
      config.addTagForChildren(RenderViewport.excludeFromScrolling);
    }
  }
}
