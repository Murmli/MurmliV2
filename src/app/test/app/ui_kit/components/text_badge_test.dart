import 'package:app/app/ui_kit/components/text_badge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/pump/pump_component.dart';

void main() {
  testWidgets('a TextBadge with onTap is one button of at least 48 that calls '
      'it once', (tester) async {
    final semanticsHandle = tester.ensureSemantics();
    var tapCount = 0;
    await pumpComponent(
      tester,
      Center(
        child: TextBadge(label: 'Neu', onTap: () => tapCount++),
      ),
    );
    final badge = find.byType(TextBadge);

    expect(tester.getSize(badge).height, greaterThanOrEqualTo(48));
    expect(
      tester.getSemantics(badge),
      isSemantics(label: 'Neu', isButton: true, hasTapAction: true),
    );
    await tester.tapAt(tester.getTopLeft(badge) + const Offset(24, 1));
    expect(tapCount, 1);
    semanticsHandle.dispose();
  });
}
