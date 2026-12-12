import 'dart:async';
import 'dart:math' as math;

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
    final hasMoreAtEnd = useState(false);
    useEffect(() {
      final index = initiallyVisibleIndex;
      if (index == null) {
        return null;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final childContexts = <BuildContext>[];
        rowKey.currentContext?.visitChildElements(childContexts.add);
        if (index < childContexts.length) {
          unawaited(
            Scrollable.ensureVisible(childContexts[index], alignment: 0.5),
          );
        }
      });
      return null;
    }, const []);

    bool trackEnd(ScrollMetrics metrics) {
      hasMoreAtEnd.value = metrics.extentAfter > 0;
      return false;
    }

    final textDirection = Directionality.of(context);
    return SizedBox(
      height: LabeledTextField.fieldHeight,
      child: ShaderMask(
        blendMode: hasMoreAtEnd.value ? BlendMode.dstIn : BlendMode.dst,
        shaderCallback: (bounds) => LinearGradient(
          begin: AlignmentDirectional.centerStart,
          end: AlignmentDirectional.centerEnd,
          colors: const [_opaque, _opaque, _transparent],
          stops: [0, math.max(0, 1 - _fadeWidth / bounds.width), 1],
        ).createShader(bounds, textDirection: textDirection),
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (notification) => trackEnd(notification.metrics),
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) => trackEnd(notification.metrics),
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
    );
  }
}
