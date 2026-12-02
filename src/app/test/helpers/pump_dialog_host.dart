import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'pump_component.dart';

Future<BuildContext> pumpDialogHost(WidgetTester tester) async {
  await pumpComponent(tester, const SizedBox());
  return tester.element(find.byType(Scaffold));
}
