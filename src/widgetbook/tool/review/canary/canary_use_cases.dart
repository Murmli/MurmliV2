import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(name: 'Overflow', type: Row, path: '[Review]/Canary')
Widget canaryOverflow(BuildContext context) => SizedBox(
  width: 100,
  child: Row(
    children: [
      Container(width: 300, height: 20, color: const Color(0xFFFF0000)),
    ],
  ),
);

@widgetbook.UseCase(name: 'Exception', type: Column, path: '[Review]/Canary')
Widget canaryException(BuildContext context) =>
    throw StateError('canary build exception');

@widgetbook.UseCase(name: 'Async', type: Text, path: '[Review]/Canary')
Widget canaryAsync(BuildContext context) => const _AsyncCanary();

@widgetbook.UseCase(name: 'Probe', type: Text, path: '[Review]/Canary')
Widget canaryProbe(BuildContext context) {
  final media = MediaQuery.of(context);
  final theme = Theme.of(context);
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('size=${media.size.width}x${media.size.height}'),
      Text('dpr=${media.devicePixelRatio}'),
      Text('brightness=${theme.brightness.name}'),
      Text('locale=${Localizations.localeOf(context)}'),
      Text('disableAnimations=${media.disableAnimations}'),
      const CircularProgressIndicator(),
    ],
  );
}

class _AsyncCanary extends StatefulWidget {
  const _AsyncCanary();

  @override
  State<_AsyncCanary> createState() => _AsyncCanaryState();
}

class _AsyncCanaryState extends State<_AsyncCanary> {
  @override
  void initState() {
    super.initState();
    unawaited(
      Future<void>.delayed(
        const Duration(milliseconds: 200),
        () => throw StateError('canary async error'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => const Text('async canary');
}
