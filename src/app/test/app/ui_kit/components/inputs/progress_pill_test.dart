import 'package:app/app/ui_kit/components/inputs/progress_pill.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';
import '../../../../helpers/reduced_motion.dart';

const _label = '2 von 16 erledigt';
const _maximumLabelWidth = 80.0;
const _maximumPillWidth = _maximumLabelWidth + 2 * AppSpacing.space8;

ProgressPill _pill({
  int checkedCount = 2,
  int totalCount = 16,
  bool isProcessing = false,
}) => ProgressPill(
  checkedCount: checkedCount,
  totalCount: totalCount,
  semanticsLabel: _label,
  isProcessing: isProcessing,
);

void main() {
  group('ProgressPill', () {
    testWidgets('normal text scale shows the counter with spaces', (
      tester,
    ) async {
      await pumpComponent(tester, _pill());

      expect(find.text('2 / 16'), findsOneWidget);
    });

    testWidgets('large text scale drops the spaces around the slash', (
      tester,
    ) async {
      await pumpComponent(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(3)),
            child: _pill(),
          ),
        ),
      );

      expect(find.text('2/16'), findsOneWidget);
      expect(find.text('2 / 16'), findsNothing);
    });

    testWidgets(
      'a long counter at large text scale stays within the label width',
      (tester) async {
        await pumpComponent(
          tester,
          Center(
            child: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(2)),
                child: _pill(checkedCount: 1000, totalCount: 1000),
              ),
            ),
          ),
        );

        expect(find.text('1000/1000'), findsOneWidget);
        expect(
          tester.getSize(find.byType(ProgressPill)).width,
          lessThanOrEqualTo(_maximumPillWidth),
        );
      },
    );

    testWidgets('semantics label is one node without a live region', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();

      await pumpComponent(tester, _pill());

      expect(
        tester.getSemantics(find.bySemanticsLabel(_label)),
        isSemantics(label: _label, isLiveRegion: false),
      );
      expect(find.bySemanticsLabel(_label), findsOneWidget);
      handle.dispose();
    });

    testWidgets('processing shows no counter', (tester) async {
      await pumpComponent(tester, _pill(isProcessing: true));

      expect(find.text('2 / 16'), findsNothing);
      expect(find.text('2/16'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('processing pill has the fixed width of 36 and height 22', (
      tester,
    ) async {
      await pumpComponent(tester, Center(child: _pill(isProcessing: true)));

      expect(tester.getSize(find.byType(ProgressPill)), const Size(36, 22));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('processing keeps a frame scheduled while animations are on', (
      tester,
    ) async {
      await pumpComponent(tester, _pill(isProcessing: true));

      await tester.pump(const Duration(milliseconds: 600));

      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('processing under reduced motion schedules no frame', (
      tester,
    ) async {
      disableAnimations(tester);

      await pumpComponent(tester, _pill(isProcessing: true));
      await tester.pump();

      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('leaving the processing state stops the turning arc', (
      tester,
    ) async {
      await pumpComponent(tester, _pill(isProcessing: true));
      await tester.pump(const Duration(milliseconds: 600));

      await pumpComponent(tester, _pill());
      await tester.pump();

      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('a new count animates the fill while animations are on', (
      tester,
    ) async {
      await pumpComponent(tester, _pill());

      await pumpComponent(tester, _pill(checkedCount: 3));
      await tester.pump();

      expect(tester.hasRunningAnimations, isTrue);
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('a new count under reduced motion leaves no frame scheduled', (
      tester,
    ) async {
      disableAnimations(tester);
      await pumpComponent(tester, _pill());

      await pumpComponent(tester, _pill(checkedCount: 3));
      await tester.pump();

      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('zero total count builds without a division error', (
      tester,
    ) async {
      await pumpComponent(tester, _pill(checkedCount: 0, totalCount: 0));

      expect(find.text('0 / 0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tap passes through to the widget behind the pill', (
      tester,
    ) async {
      var taps = 0;
      await pumpComponent(
        tester,
        Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
              ),
            ),
            Center(child: _pill()),
          ],
        ),
      );

      await tester.tap(find.byType(ProgressPill), warnIfMissed: false);

      expect(taps, 1);
    });
  });
}
