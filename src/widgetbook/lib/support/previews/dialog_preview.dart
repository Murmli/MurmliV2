import 'dart:async';

import 'package:material_ui/material_ui.dart';

class DialogPreview extends StatelessWidget {
  const DialogPreview({required this.dialog, required this.open, super.key});

  final Widget dialog;
  final Future<void> Function(BuildContext context) open;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        dialog,
        TextButton(
          onPressed: () => unawaited(open(context)),
          child: const Text('Open as dialog'),
        ),
      ],
    ),
  );
}
