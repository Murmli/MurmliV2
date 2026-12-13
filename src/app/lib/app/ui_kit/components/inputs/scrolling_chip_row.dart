import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../foundations/app_spacing.dart';
import 'labeled_text_field.dart';

const _fadeWidth = 32.0;
const _opaque = Color(0xFF000000);
const _transparent = Color(0x00000000);

class ScrollingChipRow extends HookWidget {
  const ScrollingChipRow({
    required this.children,
    this.initiallyVisibleIndex,
    super.key,
  });

  final List<Widget> children;
  final int? initiallyVisibleIndex;

  @override
  Widget build(BuildContext context) {
    final rowKey = useMemoized(GlobalKey.new);
    final hasMoreAtStart = useState(false);
    final hasMoreAtEnd = useState(false);
    useEffect(() {
      final index = initiallyVisibleIndex;
      if (index == null) {
        return null;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final childContexts = <BuildContext>[];
        rowKey.currentContext?.visitChildElements(childContexts.add);
        if (index >= childContexts.length) {
          return;
        }
        final chip = childContexts[index];
        final chipRenderObject = chip.findRenderObject();
        final rowPosition = Scrollable.of(chip).position;
        if (chipRenderObject != null &&
            !_isFullyVisible(chipRenderObject, rowPosition)) {
          unawaited(
            rowPosition.ensureVisible(chipRenderObject, alignment: 0.5),
          );
        }
      });
      return null;
    }, const []);

    bool trackEdges(ScrollMetrics metrics) {
      hasMoreAtStart.value = metrics.extentBefore > 0;
      hasMoreAtEnd.value = metrics.extentAfter > 0;
      return false;
    }

    return SizedBox(
      height: LabeledTextField.fieldHeight,
      child: _EdgeFade(
        edge: AlignmentDirectional.centerStart,
        isActive: hasMoreAtStart.value,
        child: _EdgeFade(
          edge: AlignmentDirectional.centerEnd,
          isActive: hasMoreAtEnd.value,
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (notification) => trackEdges(notification.metrics),
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) =>
                  trackEdges(notification.metrics),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  key: rowKey,
                  spacing: AppSpacing.space8,
                  children: children,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

bool _isFullyVisible(RenderObject renderObject, ScrollPosition position) {
  final viewport = RenderAbstractViewport.of(renderObject);
  final offset = position.pixels;
  return offset <= viewport.getOffsetToReveal(renderObject, 0).offset &&
      offset >= viewport.getOffsetToReveal(renderObject, 1).offset;
}

class _EdgeFade extends StatelessWidget {
  const _EdgeFade({
    required this.edge,
    required this.isActive,
    required this.child,
  });

  final AlignmentDirectional edge;
  final bool isActive;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final textDirection = Directionality.of(context);
    return ShaderMask(
      blendMode: isActive ? BlendMode.dstIn : BlendMode.dst,
      shaderCallback: (bounds) => LinearGradient(
        begin: edge,
        end: -edge,
        colors: const [_transparent, _opaque],
        stops: [0, math.min(1, _fadeWidth / bounds.width)],
      ).createShader(bounds, textDirection: textDirection),
      child: child,
    );
  }
}
