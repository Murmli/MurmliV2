import 'package:app/app/ui_kit/components/people/person_circle.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/pump/pump_component.dart';

void main() {
  group('PersonCircle', () {
    for (final (name, initial) in const [
      ('anna', 'A'),
      ('  ben', 'B'),
      ('e\u0301mile', 'E\u0301'),
      ('\u{1F469}\u200D\u{1F373} Kim', '\u{1F469}\u200D\u{1F373}'),
      ('\u{1F1E9}\u{1F1EA} Jo', '\u{1F1E9}\u{1F1EA}'),
    ]) {
      testWidgets('shows "$initial" for "$name"', (tester) async {
        await pumpComponent(tester, PersonCircle(name: name));

        expect(find.text(initial), findsOneWidget);
      });
    }

    for (final name in ['', '   ']) {
      testWidgets('shows a person instead of a letter for "$name"', (
        tester,
      ) async {
        await pumpComponent(tester, PersonCircle(name: name));

        expect(find.byIcon(Symbols.person_rounded), findsOneWidget);
      });
    }
  });
}
