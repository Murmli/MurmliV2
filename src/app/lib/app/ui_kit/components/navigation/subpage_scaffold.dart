import 'package:material_ui/material_ui.dart';

import 'subpage_header.dart';

class SubpageScaffold extends StatelessWidget {
  const SubpageScaffold({
    required this.title,
    required this.onBack,
    required this.body,
    super.key,
  });

  final String title;
  final VoidCallback onBack;
  final Widget body;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        SubpageHeader(title: title, onBack: onBack),
        Expanded(child: body),
      ],
    ),
  );
}
