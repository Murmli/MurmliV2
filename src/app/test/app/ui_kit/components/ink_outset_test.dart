import 'package:app/app/ui_kit/components/ink_outset.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/pump/pump_component.dart';

const _contentKey = Key('content');
const _childKey = Key('child');
const _neighborKey = Key('neighbor');

const _inOutset = InkOutset(
  child: Padding(
    key: _childKey,
    padding: InkOutset.contentPadding,
    child: _Content(),
  ),
);

/// Breaks into two lines at a width of 100, but into three at 84.
class _Content extends StatelessWidget {
  const _Content() : super(key: _contentKey);

  @override
  Widget build(BuildContext context) =>
      const Text('aaaa aaaa aaaa', style: TextStyle(fontSize: 10));
}

Future<void> _pump(WidgetTester tester, Widget component) => pumpComponent(
  tester,
  Align(alignment: AlignmentDirectional.topStart, child: component),
);

void main() {
  group('InkOutset', () {
    testWidgets('stretched to a fixed width keeps the padded content where it '
        'is without it', (tester) async {
      Future<Rect> contentRectOf(Widget surface) async {
        await _pump(tester, SizedBox(width: 200, child: surface));
        return tester.getRect(find.byKey(_contentKey));
      }

      final expected = await contentRectOf(const _Content());

      expect(await contentRectOf(_inOutset), expected);
    });

    testWidgets('shrink-wrapped in a row keeps the padded content and its '
        'neighbor where they are without it', (tester) async {
      Future<(Rect, Rect)> rectsOf(Widget surface) async {
        await _pump(
          tester,
          Row(
            children: [
              Flexible(child: surface),
              const SizedBox.square(key: _neighborKey, dimension: 20),
            ],
          ),
        );
        return (
          tester.getRect(find.byKey(_contentKey)),
          tester.getRect(find.byKey(_neighborKey)),
        );
      }

      final expected = await rectsOf(const _Content());

      expect(await rectsOf(_inOutset), expected);
    });

    testWidgets('its child reaches 8 px past both edges', (tester) async {
      await _pump(tester, const SizedBox(width: 200, child: _inOutset));

      final bounds = tester.getRect(find.byType(InkOutset));
      final child = tester.getRect(find.byKey(_childKey));

      expect((child.left, child.right), (bounds.left - 8, bounds.right + 8));
    });

    testWidgets('a wrapping text gets the same intrinsic height as without '
        'it', (tester) async {
      Future<double> heightOf(Widget surface) async {
        await _pump(
          tester,
          SizedBox(width: 100, child: IntrinsicHeight(child: surface)),
        );
        return tester.getSize(find.byKey(_contentKey)).height;
      }

      final expected = await heightOf(const _Content());

      expect(await heightOf(_inOutset), expected);
    });
  });
}
