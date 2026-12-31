import 'dart:async';

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../foundations/app_motion.dart';
import '../../hooks/use_curved_animation.dart';
import 'reveal_transition.dart';

class Reveal extends HookWidget {
  const Reveal({required this.isVisible, required this.child, super.key});

  final bool isVisible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final controller = useAnimationController(
      duration: AppMotion.medium(context),
      initialValue: isVisible ? 1 : 0,
    );
    final animation = useCurvedAnimation(controller);
    useEffect(() {
      unawaited(isVisible ? controller.forward() : controller.reverse());
      return null;
    }, [isVisible]);
    return ExcludeSemantics(
      excluding: !isVisible,
      child: IgnorePointer(
        ignoring: !isVisible,
        child: RevealTransition(animation: animation, child: child),
      ),
    );
  }
}
