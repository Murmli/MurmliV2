import 'package:flutter_test/flutter_test.dart';

Future<void> tapSettingsRow(WidgetTester tester, String label) async {
  final row = find.text(label);
  await tester.scrollUntilVisible(row, 100);
  await tester.ensureVisible(row);
  await tester.pump();
  await tester.tap(row);
  await tester.pumpAndSettle();
}
