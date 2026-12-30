import 'package:app/app/features/settings/views/compact_crash_reporting_switch_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_view.dart';

void main() {
  group('CompactCrashReportingSwitchView', () {
    testWidgets('its text starts at the start edge and its switch ends at the '
        'end edge of the view', (tester) async {
      await pumpView(
        tester,
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 40),
          child: CompactCrashReportingSwitchView(
            value: true,
            onChanged: (_) {},
          ),
        ),
      );

      final view = tester.getRect(find.byType(CompactCrashReportingSwitchView));
      expect(
        tester.getRect(find.text('Fehlerberichte senden')).left,
        view.left,
      );
      expect(tester.getRect(find.byType(Switch)).right, view.right);
    });
  });
}
