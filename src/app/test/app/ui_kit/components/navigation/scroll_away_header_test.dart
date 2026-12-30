import 'dart:math' as math;

import 'package:app/app/ui_kit/components/navigation/scroll_away_header.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_view.dart';
import '../../../../helpers/reduced_motion.dart';

const _topHeight = 80.0;
const _pinnedHeight = 48.0;
const _bottomHeight = 64.0;
const _sectionHeight = 40.0;
const _rowHeight = 50.0;
const _headerHeight = _topHeight + _pinnedHeight + _bottomHeight;
const _fingerStep = 10.0;

final _name = find.text('Kopf');
final _line = find.text('Abgleich');
final _field = find.byType(TextField);
final _section = find.text('Abschnitt');

Widget _host({
  int rowCount = 60,
  double topHeight = _topHeight,
  ScrollPhysics? physics,
  FocusNode? topFocusNode,
  FocusNode? bottomFocusNode,
  VoidCallback? onPinnedTap,
}) => CustomScrollView(
  physics: physics,
  slivers: [
    ScrollAwayHeader(
      top: Focus(
        focusNode: topFocusNode,
        child: SizedBox(height: topHeight, child: const Text('Kopf')),
      ),
      pinned: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPinnedTap,
        child: const SizedBox(height: _pinnedHeight, child: Text('Abgleich')),
      ),
      bottom: SizedBox(
        height: _bottomHeight,
        child: TextField(
          focusNode: bottomFocusNode,
          decoration: const InputDecoration(hintText: 'Feld'),
        ),
      ),
    ),
    const PinnedHeaderSliver(
      child: SizedBox(height: _sectionHeight, child: Text('Abschnitt')),
    ),
    SliverList.builder(
      itemCount: rowCount,
      itemBuilder: (context, index) =>
          SizedBox(height: _rowHeight, child: Text('Zeile $index')),
    ),
  ],
);

FocusNode _focusNode() {
  final focusNode = FocusNode();
  addTearDown(focusNode.dispose);
  return focusNode;
}

ScrollPosition _position(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

double _top(WidgetTester tester, Finder finder) =>
    tester.getTopLeft(finder).dy -
    tester.getTopLeft(find.byType(CustomScrollView)).dy;

void _expectShown(WidgetTester tester) {
  expect(_top(tester, _name), 0);
  expect(_name.hitTestable(), findsOneWidget);
  expect(_top(tester, _line), _topHeight);
  expect(_top(tester, _field), _topHeight + _pinnedHeight);
  expect(_field.hitTestable(), findsOneWidget);
  expect(_top(tester, _section), _headerHeight);
}

void _expectHidden(WidgetTester tester) {
  expect(_name.hitTestable(), findsNothing);
  expect(_top(tester, _line), 0);
  expect(_line.hitTestable(), findsOneWidget);
  expect(_field.hitTestable(), findsNothing);
  expect(_top(tester, _section), _pinnedHeight);
}

void _expectOnlyTopHidden(WidgetTester tester) {
  expect(_name.hitTestable(), findsNothing);
  expect(_top(tester, _line), 0);
  expect(_top(tester, _field), _pinnedHeight);
  expect(_field.hitTestable(), findsOneWidget);
  expect(_top(tester, _section), _pinnedHeight + _bottomHeight);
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

Future<void> _turnMouseWheel(WidgetTester tester, double distance) async {
  final mouse = TestPointer(1, PointerDeviceKind.mouse)
    ..hover(tester.getCenter(find.byType(CustomScrollView)));
  await tester.sendEventToBinding(mouse.scroll(Offset(0, distance)));
  await tester.pumpAndSettle();
}

Future<void> _hide(WidgetTester tester) async {
  expect(
    await scrollTowardEnd(tester, 400),
    greaterThan(_topHeight + _bottomHeight),
  );
  _expectHidden(tester);
}

Future<void> _bringBack(WidgetTester tester) async {
  await _hide(tester);
  expect(await scrollTowardTop(tester, 140), lessThan(-_topHeight));
  _expectShown(tester);
}

void main() {
  group('ScrollAwayHeader', () {
    testWidgets('at the start all parts are shown above the next sliver', (
      tester,
    ) async {
      await pumpView(tester, _host());

      _expectShown(tester);
    });

    testWidgets(
      'scrolling toward the end hides the top and the bottom part and keeps the pinned part at the top',
      (tester) async {
        await pumpView(tester, _host());

        await _hide(tester);
      },
    );

    testWidgets(
      'scrolling toward the top by less than the height of the top part keeps both parts hidden',
      (tester) async {
        await pumpView(tester, _host());
        await _hide(tester);

        final change = await scrollTowardTop(tester, 50);

        expect(change, allOf(lessThan(0), greaterThan(-_topHeight)));
        _expectHidden(tester);
      },
    );

    testWidgets(
      'scrolling toward the top by more than the height of the top part brings both parts back below the top of the scroll view',
      (tester) async {
        await pumpView(tester, _host());

        await _bringBack(tester);

        expect(_position(tester).pixels, greaterThan(_topHeight));
      },
    );

    testWidgets(
      'two scrolls toward the top that together exceed the height of the top part bring both parts back',
      (tester) async {
        await pumpView(tester, _host());
        await _hide(tester);

        final first = await scrollTowardTop(tester, 70);
        expect(first, allOf(lessThan(0), greaterThan(-_topHeight)));
        _expectHidden(tester);

        final second = await scrollTowardTop(tester, 70);
        expect(second, allOf(lessThan(0), greaterThan(-_topHeight)));
        expect(first + second, lessThan(-_topHeight));
        _expectShown(tester);
      },
    );

    testWidgets(
      'a scroll toward the end resets the distance counted toward the top',
      (tester) async {
        await pumpView(tester, _host());
        await _hide(tester);

        final first = await scrollTowardTop(tester, 70);
        expect(first, allOf(lessThan(0), greaterThan(-_topHeight)));
        expect(await scrollTowardEnd(tester, 40), greaterThan(0));
        final last = await scrollTowardTop(tester, 70);

        expect(last, allOf(lessThan(0), greaterThan(-_topHeight)));
        _expectHidden(tester);
      },
    );

    testWidgets(
      'a partly visible top part snaps out together with the bottom part when a scroll toward the end ends',
      (tester) async {
        await pumpView(tester, _host());
        await _bringBack(tester);

        final change = await scrollTowardEnd(tester, 30);

        expect(change, allOf(greaterThan(0), lessThan(_topHeight)));
        _expectHidden(tester);
      },
    );

    testWidgets(
      'partly visible parts follow a scroll toward the top by its whole distance and snap in together when it ends',
      (tester) async {
        await pumpView(tester, _host());
        await _bringBack(tester);
        final position = _position(tester);
        final gesture = await tester.startGesture(
          tester.getCenter(find.byType(CustomScrollView)),
        );
        await _moveFinger(tester, gesture, -130);
        expect(_name.hitTestable(), findsNothing);
        final fieldTopBefore = _top(tester, _field);
        expect(
          fieldTopBefore,
          inExclusiveRange(_pinnedHeight - _bottomHeight, _pinnedHeight),
        );
        final pixelsBefore = position.pixels;

        await _moveFinger(tester, gesture, 20);

        expect(
          _top(tester, _field) - fieldTopBefore,
          pixelsBefore - position.pixels,
        );
        await gesture.up();
        await tester.pumpAndSettle();
        _expectShown(tester);
      },
    );

    testWidgets(
      'scrolling toward the top with a screen reader brings both parts back',
      (tester) async {
        final handle = tester.ensureSemantics();
        await pumpView(tester, _host());
        for (var page = 0; page < 3; page++) {
          tester.semantics.scrollUp();
          await tester.pumpAndSettle();
        }
        _expectHidden(tester);

        tester.semantics.scrollDown();
        await tester.pumpAndSettle();

        expect(_position(tester).pixels, greaterThan(_headerHeight));
        _expectShown(tester);
        handle.dispose();
      },
    );

    testWidgets(
      'steps of a mouse wheel toward the top bring both parts back once they add up to more than the height of the top part',
      (tester) async {
        await pumpView(tester, _host());
        await _turnMouseWheel(tester, 600);
        _expectHidden(tester);

        await _turnMouseWheel(tester, -60);
        _expectHidden(tester);

        await _turnMouseWheel(tester, -60);
        _expectShown(tester);

        await _turnMouseWheel(tester, 60);
        _expectHidden(tester);
      },
    );

    testWidgets(
      'jumping closer to the top keeps both parts hidden until the offset reaches the top',
      (tester) async {
        await pumpView(tester, _host());
        await _hide(tester);
        final position = _position(tester);
        expect(position.pixels - 100, greaterThan(_topHeight + _bottomHeight));

        position.jumpTo(position.pixels - 100);
        await tester.pump();
        _expectHidden(tester);

        position.jumpTo(0);
        await tester.pump();
        _expectShown(tester);
      },
    );

    testWidgets(
      'content shorter than the viewport leaves all parts shown when scrolled toward the end',
      (tester) async {
        await pumpView(tester, _host(rowCount: 3));

        final change = await scrollTowardEnd(tester, 300);

        expect(change, 0);
        expect(_position(tester).pixels, 0);
        _expectShown(tester);
      },
    );

    testWidgets(
      'pulling beyond the start keeps all parts at the top and moves only the rows',
      (tester) async {
        await pumpView(tester, _host(physics: const BouncingScrollPhysics()));
        final gesture = await tester.startGesture(
          tester.getCenter(find.byType(CustomScrollView)),
        );

        await _moveFinger(tester, gesture, 100);

        final pixels = _position(tester).pixels;
        expect(pixels, lessThan(0));
        _expectShown(tester);
        expect(
          _top(tester, find.text('Zeile 0')),
          _headerHeight + _sectionHeight - pixels,
        );
        await gesture.up();
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'under reduced motion both parts are shown completely one frame after a scroll toward the top ends',
      (tester) async {
        disableAnimations(tester);
        await pumpView(tester, _host());
        await _hide(tester);

        final change = await scrollTowardTop(tester, 140, settle: false);
        await tester.pump();

        expect(change, lessThan(-_topHeight));
        _expectShown(tester);
      },
    );

    testWidgets(
      'the pinned part takes the taps where the bottom part lies behind it',
      (tester) async {
        final bottomFocusNode = _focusNode();
        var taps = 0;
        await pumpView(
          tester,
          _host(bottomFocusNode: bottomFocusNode, onPinnedTap: () => taps++),
        );
        _position(tester).jumpTo(_topHeight + 40);
        await tester.pump();
        expect(_top(tester, _line), 0);
        expect(_top(tester, _field), lessThan(_pinnedHeight / 2));

        await tester.tapAt(
          tester.getTopLeft(find.byType(CustomScrollView)) +
              const Offset(100, _pinnedHeight / 2),
        );
        await tester.pump();

        expect(taps, 1);
        expect(bottomFocusNode.hasFocus, isFalse);
      },
    );

    testWidgets(
      'the next pinned sliver stays directly below the shown parts while they move out and back in',
      (tester) async {
        await pumpView(tester, _host());
        final gesture = await tester.startGesture(
          tester.getCenter(find.byType(CustomScrollView)),
        );
        final sectionTops = <double>{};

        for (final fingerDistance in [
          for (var step = 0; step < 24; step++) -_fingerStep,
          for (var step = 0; step < 24; step++) _fingerStep,
        ]) {
          await _moveFinger(tester, gesture, fingerDistance);
          final sectionTop = _top(tester, _section);
          sectionTops.add(sectionTop);
          expect(
            sectionTop,
            math.max(
              _top(tester, _line) + _pinnedHeight,
              _top(tester, _field) + _bottomHeight,
            ),
          );
        }

        expect(sectionTops, contains(_pinnedHeight));
        expect(sectionTops, contains(_headerHeight));
        expect(
          sectionTops,
          contains(inExclusiveRange(_pinnedHeight, _headerHeight)),
        );
        await gesture.up();
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'a row revealed from above the view lands below the parts that are shown',
      (tester) async {
        final row = find.text('Zeile 1', skipOffstage: false);
        await pumpView(tester, _host());
        await _hide(tester);

        tester.renderObject(row).showOnScreen();
        await tester.pump();

        expect(_top(tester, row), _pinnedHeight + _sectionHeight);

        await scrollTowardEnd(tester, 200);
        await scrollTowardTop(tester, 140);
        _expectShown(tester);
        tester.renderObject(row).showOnScreen();
        await tester.pump();

        expect(_top(tester, row), _headerHeight + _sectionHeight);
      },
    );

    testWidgets('hidden parts are missing from semantics until they return', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpView(tester, _host());
      expect(find.semantics.byLabel('Kopf'), findsOneWidget);
      expect(find.semantics.byLabel('Feld'), findsOneWidget);

      await _hide(tester);
      expect(find.semantics.byLabel('Kopf'), findsNothing);
      expect(find.semantics.byLabel('Abgleich'), findsOneWidget);
      expect(find.semantics.byLabel('Feld'), findsNothing);

      await scrollTowardTop(tester, 140);
      expect(find.semantics.byLabel('Kopf'), findsOneWidget);
      expect(find.semantics.byLabel('Feld'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a part that grows while both are hidden stays hidden', (
      tester,
    ) async {
      await pumpView(tester, _host());
      await _hide(tester);

      await pumpView(tester, _host(topHeight: _topHeight + 40));

      _expectHidden(tester);
    });

    group('focus', () {
      testWidgets(
        'while the bottom part has it, scrolling toward the end hides only the top part',
        (tester) async {
          await pumpView(tester, _host());
          await tester.tap(_field);

          await scrollTowardEnd(tester, 400);

          _expectOnlyTopHidden(tester);
        },
      );

      testWidgets(
        'while the bottom part has it, the top part returns after a scroll toward the top by its own height',
        (tester) async {
          await pumpView(tester, _host());
          await tester.tap(_field);
          await scrollTowardEnd(tester, 400);

          final first = await scrollTowardTop(tester, 50);
          expect(first, allOf(lessThan(0), greaterThan(-_topHeight)));
          _expectOnlyTopHidden(tester);

          final second = await scrollTowardTop(tester, 70);
          expect(first + second, lessThan(-_topHeight));
          _expectShown(tester);
        },
      );

      testWidgets(
        'while the bottom part has it, the top part leaves a view that has no room for all parts and a row, and stays away until there is room',
        (tester) async {
          Widget hostOfHeight(double height) => Align(
            alignment: AlignmentDirectional.topStart,
            child: SizedBox(height: height, child: _host()),
          );
          await pumpView(tester, hostOfHeight(600));
          await _bringBack(tester);
          await tester.tap(_field);
          await tester.pumpAndSettle();
          _expectShown(tester);
          final pixels = _position(tester).pixels;

          await pumpView(tester, hostOfHeight(_headerHeight - 20));
          await tester.pumpAndSettle();
          _expectOnlyTopHidden(tester);
          expect(_position(tester).pixels, pixels);

          await _turnMouseWheel(tester, -120);
          _expectOnlyTopHidden(tester);

          await pumpView(tester, hostOfHeight(600));
          await _turnMouseWheel(tester, -120);
          _expectShown(tester);
        },
      );

      testWidgets(
        'while the top part has it, scrolling toward the end hides nothing',
        (tester) async {
          final topFocusNode = _focusNode();
          await pumpView(tester, _host(topFocusNode: topFocusNode));
          topFocusNode.requestFocus();
          await tester.pump();

          await scrollTowardEnd(tester, 400);

          _expectShown(tester);
        },
      );

      testWidgets(
        'when it moves directly from the top to the bottom part, scrolling toward the end hides only the top part',
        (tester) async {
          final topFocusNode = _focusNode();
          final bottomFocusNode = _focusNode();
          await pumpView(
            tester,
            _host(topFocusNode: topFocusNode, bottomFocusNode: bottomFocusNode),
          );
          topFocusNode.requestFocus();
          await tester.pump();
          bottomFocusNode.requestFocus();
          await tester.pump();

          await scrollTowardEnd(tester, 400);

          _expectOnlyTopHidden(tester);
        },
      );

      testWidgets(
        'when it moves directly from the bottom to the top part, scrolling toward the end hides nothing',
        (tester) async {
          final topFocusNode = _focusNode();
          final bottomFocusNode = _focusNode();
          await pumpView(
            tester,
            _host(topFocusNode: topFocusNode, bottomFocusNode: bottomFocusNode),
          );
          bottomFocusNode.requestFocus();
          await tester.pump();
          topFocusNode.requestFocus();
          await tester.pump();

          await scrollTowardEnd(tester, 400);

          _expectShown(tester);
        },
      );

      testWidgets(
        'arriving in the hidden bottom part slides that part in without scrolling',
        (tester) async {
          final bottomFocusNode = _focusNode();
          await pumpView(tester, _host(bottomFocusNode: bottomFocusNode));
          await _hide(tester);
          final pixels = _position(tester).pixels;

          bottomFocusNode.requestFocus();
          await tester.idle();
          await tester.pump();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          expect(
            _top(tester, _field),
            inExclusiveRange(_pinnedHeight - _bottomHeight, _pinnedHeight),
          );
          await tester.pumpAndSettle();

          _expectOnlyTopHidden(tester);
          expect(_position(tester).pixels, pixels);
        },
      );

      testWidgets(
        'a scroll that starts while the bottom part slides in does not stop it halfway',
        (tester) async {
          final bottomFocusNode = _focusNode();
          await pumpView(tester, _host(bottomFocusNode: bottomFocusNode));
          await _hide(tester);
          bottomFocusNode.requestFocus();
          await tester.idle();
          await tester.pump();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          expect(_top(tester, _field), lessThan(_pinnedHeight));

          await scrollTowardEnd(tester, 60);

          _expectOnlyTopHidden(tester);
        },
      );

      testWidgets(
        'arriving in the hidden top part slides both parts in without scrolling',
        (tester) async {
          final topFocusNode = _focusNode();
          await pumpView(tester, _host(topFocusNode: topFocusNode));
          await _hide(tester);
          final pixels = _position(tester).pixels;

          topFocusNode.requestFocus();
          await tester.pumpAndSettle();

          _expectShown(tester);
          expect(_position(tester).pixels, pixels);
        },
      );

      testWidgets(
        'arriving in the hidden bottom part shows it one frame later under reduced motion',
        (tester) async {
          disableAnimations(tester);
          final bottomFocusNode = _focusNode();
          await pumpView(tester, _host(bottomFocusNode: bottomFocusNode));
          await _hide(tester);

          bottomFocusNode.requestFocus();
          await tester.idle();
          await tester.pump();

          _expectOnlyTopHidden(tester);
        },
      );

      testWidgets(
        'arriving in the bottom part while both parts snap out keeps the bottom part',
        (tester) async {
          await pumpView(tester, _host());
          await _bringBack(tester);
          await scrollTowardEnd(tester, 30, settle: false);
          await tester.pump();
          expect(_top(tester, _field), greaterThan(_pinnedHeight));

          await tester.tap(_field);
          await tester.pumpAndSettle();

          _expectOnlyTopHidden(tester);
        },
      );

      testWidgets(
        'leaving the bottom part moves nothing until the next scroll toward the end hides it',
        (tester) async {
          final bottomFocusNode = _focusNode();
          await pumpView(tester, _host(bottomFocusNode: bottomFocusNode));
          await tester.tap(_field);
          await scrollTowardEnd(tester, 400);

          bottomFocusNode.unfocus();
          await tester.pumpAndSettle();
          _expectOnlyTopHidden(tester);

          await scrollTowardEnd(tester, 40);
          _expectHidden(tester);
        },
      );

      testWidgets('typing in a scrolled list keeps the scroll offset', (
        tester,
      ) async {
        await pumpView(tester, _host());
        await _bringBack(tester);
        final pixels = _position(tester).pixels;

        await tester.enterText(_field, 'Milch');
        await tester.pumpAndSettle();
        await tester.enterText(_field, 'Milch und Brot');
        await tester.pumpAndSettle();

        expect(_position(tester).pixels, pixels);
        _expectShown(tester);
      });
    });
  });
}
