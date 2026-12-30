import 'package:app/app/ui_kit/components/people/person_circle.dart';
import 'package:app/app/ui_kit/components/people/person_circle_row.dart';
import 'package:app/app/ui_kit/components/tap_target.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

const _names = ['Anna', 'Ben', 'Clara', 'David', 'Emil'];

Future<void> _pumpRow(
  WidgetTester tester, {
  double width = 100,
  List<String> names = _names,
  AlignmentGeometry alignment = AlignmentDirectional.center,
  VoidCallback? onTap,
}) => pumpComponent(
  tester,
  Align(
    alignment: alignment,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: PersonCircleRow(
        circles: [for (final name in names) PersonCircle(name: name)],
        semanticLabel: names.join(', '),
        onTap: onTap,
      ),
    ),
  ),
);

void main() {
  group('PersonCircleRow', () {
    testWidgets('shows every circle when they fit', (tester) async {
      await _pumpRow(tester, names: ['Anna', 'Ben', 'Clara']);

      expect(find.text('C'), findsOneWidget);
      expect(find.textContaining('+'), findsNothing);
    });

    testWidgets('shows the first ones and counts the rest when space is '
        'short', (tester) async {
      await _pumpRow(tester);

      expect(find.text('A'), findsOneWidget);
      expect(find.text('B'), findsOneWidget);
      expect(find.text('C'), findsNothing);
      expect(find.text('+3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tappable circles start at the same edge as circles that are '
        'not tappable', (tester) async {
      Future<double> startOfCircles({VoidCallback? onTap}) async {
        await _pumpRow(
          tester,
          width: 400,
          alignment: AlignmentDirectional.centerStart,
          onTap: onTap,
        );
        return tester.getTopLeft(find.byType(PersonCircle).first).dx;
      }

      final startOfPlainCircles = await startOfCircles();

      expect(await startOfCircles(onTap: () {}), startOfPlainCircles);
    });

    testWidgets('names everybody in one label without being a button', (
      tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      await _pumpRow(tester);

      expect(
        tester.getSemantics(find.byType(PersonCircleRow)),
        isSemantics(label: 'Anna, Ben, Clara, David, Emil', isButton: false),
      );
      semanticsHandle.dispose();
    });

    testWidgets('with onTap it is one button of at least 48 that calls it '
        'once', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      var tapCount = 0;
      await _pumpRow(tester, names: ['Anna'], onTap: () => tapCount++);

      final size = tester.getSize(find.byType(PersonCircleRow));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      expect(
        tester.getSemantics(find.byType(TapTarget)),
        isSemantics(label: 'Anna', isButton: true, hasTapAction: true),
      );
      await tester.tap(find.byType(PersonCircleRow));
      expect(tapCount, 1);
      semanticsHandle.dispose();
    });
  });
}
