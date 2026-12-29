import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../foundations/app_motion.dart';

mixin RevealAnimation<T extends StatefulWidget>
    on State<T>, SingleTickerProviderStateMixin<T> {
  late final _controller = AnimationController(
    vsync: this,
    value: isShown(widget) ? 1 : 0,
  );
  late final revealAnimation = CurvedAnimation(
    parent: _controller,
    curve: AppMotion.curve,
    reverseCurve: AppMotion.reverseCurve,
  );

  bool isShown(T widget);

  @override
  void didUpdateWidget(T oldWidget) {
    super.didUpdateWidget(oldWidget);
    final isNowShown = isShown(widget);
    if (isShown(oldWidget) == isNowShown) {
      return;
    }
    final duration = AppMotion.medium(context);
    _controller
      ..duration = duration
      ..reverseDuration = duration;
    unawaited(isNowShown ? _controller.forward() : _controller.reverse());
  }

  @override
  void dispose() {
    revealAnimation.dispose();
    _controller.dispose();
    super.dispose();
  }
}
