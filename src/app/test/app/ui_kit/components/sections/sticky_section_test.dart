import 'package:app/app/ui_kit/components/motion/diff_sliver_list.dart';
import 'package:app/app/ui_kit/components/motion/reveal_transition.dart';
import 'package:app/app/ui_kit/components/sections/card_sliver.dart';
import 'package:app/app/ui_kit/components/sections/sticky_section.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';
import '../../../../helpers/reduced_motion.dart';

const _entryFieldHeight = 64.0;
const _headerHeight = 28.0;
const _headerGap = 4.0;
const _sectionGap = 12.0;
const _rowHeight = 48.0;
const _rowsPerSection = 500;
const _mediumDuration = Duration(milliseconds: 300);
const _firstHeaderKey = Key('header-first');
const _secondHeaderKey = Key('header-second');

class _TestRow extends StatelessWidget {
  const _TestRow(this.label);

  final String label;

  @override
  Widget build(BuildContext context) =>
      SizedBox(height: _rowHeight, child: Text(label));
}

List<String> _ids(String prefix, int count) => [
  for (var index = 0; index < count; index++) '$prefix$index',
];

class _Header extends StatelessWidget {
  const _Header({required this.headerKey, required this.label, this.onTap});

  final Key headerKey;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: SizedBox(key: headerKey, height: _headerHeight, child: Text(label)),
  );
}

Widget _section({
  required Key headerKey,
  required String label,
  required List<String> ids,
  CardSliverVariant variant = CardSliverVariant.elevated,
  bool isVisible = true,
  VoidCallback? onHeaderTap,
}) => StickySection(
  isVisible: isVisible,
  header: _Header(headerKey: headerKey, label: label, onTap: onHeaderTap),
  body: CardSliver(
    variant: variant,
    sliver: DiffSliverList<String>(
      items: ids,
      idOf: (id) => id,
      itemBuilder: (context, id, index) => _TestRow(id),
    ),
  ),
);

Future<void> _pumpSections(
  WidgetTester tester, {
  bool isFirstVisible = true,
  List<String>? thirdIds,
  VoidCallback? onFirstHeaderTap,
}) => pumpComponent(
  tester,
  CustomScrollView(
    slivers: [
      const PinnedHeaderSliver(
        child: ColoredBox(
          color: Colors.white,
          child: SizedBox(height: _entryFieldHeight),
        ),
      ),
      _section(
        headerKey: _firstHeaderKey,
        label: 'First section',
        ids: _ids('first', _rowsPerSection),
        isVisible: isFirstVisible,
        onHeaderTap: onFirstHeaderTap,
      ),
      _section(
        headerKey: _secondHeaderKey,
        label: 'Second section',
        ids: _ids('second', _rowsPerSection),
      ),
      _section(
        headerKey: const Key('header-third'),
        label: 'Third section',
        ids: thirdIds ?? _ids('third', 5),
        variant: CardSliverVariant.tinted,
      ),
    ],
  ),
);

ScrollPosition _position(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable)).position;

Future<void> _jumpTo(WidgetTester tester, double offset) async {
  _position(tester).jumpTo(offset);
  await tester.pump();
}

double _headerTop(WidgetTester tester, Key key) =>
    tester.getTopLeft(find.byKey(key)).dy;

double _extentOfRevealTransitions(WidgetTester tester, Key headerKey) => tester
    .getSize(
      find.ancestor(
        of: find.byKey(headerKey, skipOffstage: false),
        matching: find.byType(RevealTransition, skipOffstage: false),
      ),
    )
    .height;

void main() {
  group('StickySection', () {
    testWidgets(
      '1,000 rows in two sections keep only a few rows alive at any scroll position',
      (tester) async {
        await _pumpSections(tester);

        expect(find.byType(_TestRow), findsWidgets);
        expect(find.byType(_TestRow).evaluate().length, lessThan(60));

        final maximum = _position(tester).maxScrollExtent;
        await _jumpTo(tester, maximum / 2);
        expect(find.byType(_TestRow).evaluate().length, lessThan(60));

        await _jumpTo(tester, maximum);
        expect(find.byType(_TestRow).evaluate().length, lessThan(60));
      },
    );

    testWidgets('the header pins directly under the entry field', (
      tester,
    ) async {
      await _pumpSections(tester);

      await _jumpTo(tester, 500);

      expect(_headerTop(tester, _firstHeaderKey), _entryFieldHeight);
    });

    testWidgets(
      'the header of the next section pushes the previous header out',
      (tester) async {
        await _pumpSections(tester);
        final firstSectionExtent =
            _headerHeight +
            _headerGap +
            _rowsPerSection * _rowHeight +
            _sectionGap;

        await _jumpTo(tester, _entryFieldHeight + firstSectionExtent - 40);

        expect(_headerTop(tester, _secondHeaderKey), _entryFieldHeight);
        expect(
          _headerTop(tester, _firstHeaderKey),
          lessThan(_headerTop(tester, _secondHeaderKey)),
        );
      },
    );

    testWidgets(
      'hiding a section shrinks its header and gap to zero height over the short duration',
      (tester) async {
        await _pumpSections(tester);
        expect(
          _extentOfRevealTransitions(tester, _firstHeaderKey),
          _headerHeight + _headerGap,
        );

        await _pumpSections(tester, isFirstVisible: false);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(
          _extentOfRevealTransitions(tester, _firstHeaderKey),
          inExclusiveRange(0, _headerHeight + _headerGap),
        );

        await tester.pump(_mediumDuration);

        expect(_extentOfRevealTransitions(tester, _firstHeaderKey), 0);
      },
    );

    testWidgets(
      'hiding and showing a section happens in one frame under reduced motion',
      (tester) async {
        disableAnimations(tester);
        await _pumpSections(tester);

        await _pumpSections(tester, isFirstVisible: false);
        await tester.pump();

        expect(_extentOfRevealTransitions(tester, _firstHeaderKey), 0);

        await _pumpSections(tester);
        await tester.pump();

        expect(
          _extentOfRevealTransitions(tester, _firstHeaderKey),
          _headerHeight + _headerGap,
        );
      },
    );

    testWidgets(
      'a section hidden from the start has no extent and no semantics',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await _pumpSections(tester, isFirstVisible: false);

        expect(_extentOfRevealTransitions(tester, _firstHeaderKey), 0);
        expect(find.semantics.byLabel('First section'), findsNothing);
        semantics.dispose();
      },
    );

    testWidgets(
      'the header of a hiding section takes no taps and has no semantics while it still shrinks',
      (tester) async {
        final semantics = tester.ensureSemantics();
        var taps = 0;
        await _pumpSections(tester, onFirstHeaderTap: () => taps++);
        final corner =
            tester.getTopLeft(find.byKey(_firstHeaderKey)) + const Offset(2, 2);
        await tester.tapAt(corner);
        expect(taps, 1);
        expect(find.semantics.byLabel('First section'), findsOneWidget);

        await _pumpSections(
          tester,
          isFirstVisible: false,
          onFirstHeaderTap: () => taps++,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        await tester.tapAt(corner);

        expect(taps, 1);
        expect(find.semantics.byLabel('First section'), findsNothing);
        semantics.dispose();
      },
    );

    testWidgets(
      'the keyboard reaches the header only while the section is visible',
      (tester) async {
        var activations = 0;
        await _pumpSections(tester, onFirstHeaderTap: () => activations++);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(activations, 1);

        await _pumpSections(
          tester,
          isFirstVisible: false,
          onFirstHeaderTap: () => activations++,
        );
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);

        expect(activations, 1);
      },
    );

    testWidgets(
      'an empty item list collapses the rows of a section without a timer',
      (tester) async {
        await _pumpSections(tester);
        await _jumpTo(tester, _position(tester).maxScrollExtent);
        expect(find.text('third4'), findsOneWidget);

        await _pumpSections(tester, thirdIds: const []);
        await tester.pumpAndSettle();

        expect(find.textContaining('third', skipOffstage: false), findsNothing);
      },
    );
  });
}
