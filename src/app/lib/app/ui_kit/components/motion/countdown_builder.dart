import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// Rebuilds once per second with what is left of [remaining], rounded up to
/// whole seconds, also while animations are disabled. Another [remaining]
/// starts the countdown again. No time passes for it while the app shows no
/// frames, so the caller passes a new value on the return to the foreground.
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

class _CountdownBuilderState extends State<CountdownBuilder>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late Duration _shown;

  @override
  void initState() {
    super.initState();
    _shown = _roundedUp(widget.remaining);
    _ticker = createTicker(_tick)..start();
  }

  @override
  void didUpdateWidget(CountdownBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.remaining != widget.remaining) {
      _shown = _roundedUp(widget.remaining);
      _ticker
        ..stop()
        ..start();
    }
  }

  void _tick(Duration elapsed) {
    final left = widget.remaining - elapsed;
    final shown = _roundedUp(left);
    if (shown != _shown) {
      setState(() => _shown = shown);
    }
    if (left <= Duration.zero) {
      _ticker.stop();
      widget.onExpired();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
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
