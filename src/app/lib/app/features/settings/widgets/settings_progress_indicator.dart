import 'package:material_ui/material_ui.dart';

class SettingsProgressIndicator extends StatelessWidget {
  const SettingsProgressIndicator({super.key});

  @override
  Widget build(BuildContext context) =>
      const SizedBox.square(dimension: 16, child: CircularProgressIndicator());
}
