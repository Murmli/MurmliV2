import 'dart:math' as math;

import 'package:app/app/ui_kit/components/navigation/scroll_away_header.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_view.dart';
import '../../../../helpers/reduced_motion.dart';

const _headerHeight = 80.0;
const _pinnedHeight = 40.0;
const _rowHeight = 50.0;
const _fingerStep = 10.0;

Widget _host({int rowCount = 60}) => CustomScrollView(
  slivers: [
    const ScrollAwayHeader(
      child: SizedBox(height: _headerHeight, child: Text('Kopf')),
    ),
    const PinnedHeaderSliver(
      child: SizedBox(height: _pinnedHeight, child: Text('Feld')),
    ),
    SliverList.builder(
      itemCount: rowCount,
      itemBuilder: (context, index) =>
          SizedBox(height: _rowHeight, child: Text('Zeile $index')),
    ),
  ],
);

ScrollPosition _position(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable)).position;

double _top(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text)).dy -
    tester.getTopLeft(find.byType(CustomScrollView)).dy;

void _expectShown(WidgetTester tester) {
  expect(_top(tester, 'Kopf'), 0);
  expect(find.text('Kopf').hitTestable(), findsOneWidget);
  expect(_top(tester, 'Feld'), _headerHeight);
}

void _expectHidden(WidgetTester tester) {
  expect(find.text('Kopf').hitTestable(), findsNothing);
  expect(_top(tester, 'Feld'), 0);
}

Future<void> _moveFinger(
  WidgetTester tester,
  TestGesture gesture,
  double distance,
) async {
  var remaining = distance.abs();
  while (remaining > 0) {
    final step = math.min(_fingerStep, remaining);
    await gesture.moveBy(Offset(0, distance.sign * step));
    await tester.pump();
    remaining -= step;
  }
}

Future<double> _scroll(
  WidgetTester tester,
  double fingerDistance, {
  required bool settle,
}) async {
  final position = _position(tester);
  final pixelsBefore = position.pixels;
  final gesture = await tester.startGesture(
    tester.getCenter(find.byType(CustomScrollView)),
  );
  await _moveFinger(tester, gesture, fingerDistance);
  await gesture.up();
  if (settle) {
    await tester.pumpAndSettle();
  }
  return position.pixels - pixelsBefore;
}

Future<double> scrollTowardEnd(
  WidgetTester tester,
  double distance, {
  bool settle = true,
}) => _scroll(tester, -distance, settle: settle);

Future<double> scrollTowardTop(
  WidgetTester tester,
  double distance, {
  bool settle = true,
}) => _scroll(tester, distance, settle: settle);

Future<void> _hide(WidgetTester tester) async {
  expect(await scrollTowardEnd(tester, 300), greaterThan(_headerHeight));
  _expectHidden(tester);
}

Future<void> _bringBack(WidgetTester tester) async {
  await _hide(tester);
  expect(await scrollTowardTop(tester, 140), lessThan(-_headerHeight));
  _expectShown(tester);
}

void main() {
  group('ScrollAwayHeader', () {
    testWidgets('at the start the header is shown above the pinned sliver', (
      tester,
    ) async {
      await pumpView(tester, _host());

      _expectShown(tester);
    });

    testWidgets(
      'scrolling toward the end by more than its height hides the header and moves the pinned sliver to the top',
      (tester) async {
        await pumpView(tester, _host());

        await _hide(tester);
      },
    );

    testWidgets(
      'scrolling toward the top by less than its height keeps the hidden header hidden',
      (tester) async {
        await pumpView(tester, _host());
        await _hide(tester);

        final change = await scrollTowardTop(tester, 50);

        expect(change, allOf(lessThan(0), greaterThan(-_headerHeight)));
        _expectHidden(tester);
      },
    );

    testWidgets(
      'scrolling toward the top by more than its height brings the hidden header back below the top of the scroll view',
      (tester) async {
        await pumpView(tester, _host());

        await _bringBack(tester);
      },
    );

    testWidgets(
      'two scrolls toward the top that together exceed its height bring the hidden header back',
      (tester) async {
        await pumpView(tester, _host());
        await _hide(tester);

        final first = await scrollTowardTop(tester, 70);
        expect(first, allOf(lessThan(0), greaterThan(-_headerHeight)));
        _expectHidden(tester);

        final second = await scrollTowardTop(tester, 70);
        expect(second, allOf(lessThan(0), greaterThan(-_headerHeight)));
        expect(first + second, lessThan(-_headerHeight));
        _expectShown(tester);
      },
    );

    testWidgets(
      'a scroll toward the end resets the distance counted toward the top',
      (tester) async {
        await pumpView(tester, _host());
        await _hide(tester);

        final first = await scrollTowardTop(tester, 70);
        expect(first, allOf(lessThan(0), greaterThan(-_headerHeight)));
        expect(await scrollTowardEnd(tester, 40), greaterThan(0));
        final last = await scrollTowardTop(tester, 70);

        expect(last, allOf(lessThan(0), greaterThan(-_headerHeight)));
        _expectHidden(tester);
      },
    );

    testWidgets(
      'a partly visible header snaps out when a scroll toward the end ends',
      (tester) async {
        await pumpView(tester, _host());
        await _bringBack(tester);

        final change = await scrollTowardEnd(tester, 30);

        expect(change, allOf(greaterThan(0), lessThan(_headerHeight)));
        _expectHidden(tester);
      },
    );

    testWidgets(
      'a partly visible header follows a scroll toward the top by its whole distance and snaps in when it ends',
      (tester) async {
        await pumpView(tester, _host());
        await _bringBack(tester);
        final position = _position(tester);
        final gesture = await tester.startGesture(
          tester.getCenter(find.byType(CustomScrollView)),
        );
        final pixelsAtStart = position.pixels;
        await _moveFinger(tester, gesture, -30);
        expect(
          pixelsAtStart - position.pixels,
          allOf(lessThan(0), greaterThan(-_headerHeight)),
        );
        final headerTopBefore = _top(tester, 'Kopf');
        final pixelsBefore = position.pixels;

        await _moveFinger(tester, gesture, 20);

        expect(headerTopBefore, lessThan(0));
        expect(
          _top(tester, 'Kopf') - headerTopBefore,
          pixelsBefore - position.pixels,
        );
        await gesture.up();
        await tester.pumpAndSettle();
        _expectShown(tester);
      },
    );

    testWidgets(
      'jumping closer to the top keeps the hidden header hidden until the offset reaches the top',
      (tester) async {
        await pumpView(tester, _host());
        await _hide(tester);
        final position = _position(tester);
        expect(position.pixels - 100, greaterThan(_headerHeight));

        position.jumpTo(position.pixels - 100);
        await tester.pump();
        _expectHidden(tester);

        position.jumpTo(0);
        await tester.pump();
        _expectShown(tester);
      },
    );

    testWidgets(
      'content shorter than the viewport leaves the header shown when scrolled toward the end',
      (tester) async {
        await pumpView(tester, _host(rowCount: 3));

        final change = await scrollTowardEnd(tester, 300);

        expect(change, 0);
        expect(_position(tester).pixels, 0);
        _expectShown(tester);
      },
    );

    testWidgets(
      'under reduced motion the header is shown completely one frame after a scroll toward the top ends',
      (tester) async {
        disableAnimations(tester);
        await pumpView(tester, _host());
        await _hide(tester);

        final change = await scrollTowardTop(tester, 140, settle: false);
        await tester.pump();

        expect(change, lessThan(-_headerHeight));
        _expectShown(tester);
      },
    );
  });
}
