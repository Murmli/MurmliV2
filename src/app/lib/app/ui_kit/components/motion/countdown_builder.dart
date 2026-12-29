import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Rebuilds once per second with what is left of [remaining], rounded up to
/// whole seconds, also while animations are disabled. Another [remaining]
/// starts the countdown again. In the background the system may suspend it at
/// any time, so the caller passes a new value on the return to the foreground.
class CountdownBuilder extends StatefulWidget {
  const CountdownBuilder({
    required this.remaining,
    required this.onExpired,
    required this.builder,
    super.key,
  });

  final Duration remaining;
  final VoidCallback onExpired;
  final Widget Function(BuildContext context, Duration remaining) builder;

  @override
  State<CountdownBuilder> createState() => _CountdownBuilderState();
}

class _CountdownBuilderState extends State<CountdownBuilder> {
  static const _second = Duration(seconds: 1);

  Timer? _timer;
  late Duration _shown;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(CountdownBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.remaining != widget.remaining) {
      _start();
    }
  }

  void _start() {
    _timer?.cancel();
    _shown = _roundedUp(widget.remaining);
    final next = _shown - _second;
    final untilNext = widget.remaining > Duration.zero
        ? widget.remaining - next
        : Duration.zero;
    _timer = Timer(untilNext, () {
      // timer.tick also counts skipped ticks, so delays do not add up.
      _timer = Timer.periodic(
        _second,
        (timer) => _show(next - _second * timer.tick),
      );
      _show(next);
    });
  }

  void _show(Duration left) {
    final shown = _roundedUp(left);
    if (shown != _shown) {
      setState(() => _shown = shown);
    }
    if (shown == Duration.zero) {
      _timer?.cancel();
      widget.onExpired();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _shown);
}

Duration _roundedUp(Duration duration) => duration <= Duration.zero
    ? Duration.zero
    : Duration(
        seconds: (duration.inMicroseconds / Duration.microsecondsPerSecond)
            .ceil(),
      );
