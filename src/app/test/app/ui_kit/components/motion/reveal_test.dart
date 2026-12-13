import 'package:app/app/ui_kit/components/motion/reveal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';
import '../../../../helpers/reduced_motion.dart';

const _childHeight = 60.0;
const _mediumDuration = Duration(milliseconds: 300);

class _Host extends StatelessWidget {
  const _Host({
    required this.isVisible,
    required this.onChildTap,
    required this.onBelowTap,
  });

  final bool isVisible;
  final VoidCallback onChildTap;
  final VoidCallback onBelowTap;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onBelowTap,
        ),
      ),
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: Reveal(
          isVisible: isVisible,
          child: Semantics(
            label: 'revealed child',
            button: true,
            onTap: onChildTap,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onChildTap,
              child: const SizedBox(
                width: double.infinity,
                height: _childHeight,
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

Future<void> _pumpHost(
  WidgetTester tester, {
  required bool isVisible,
  VoidCallback? onChildTap,
  VoidCallback? onBelowTap,
}) => pumpComponent(
  tester,
  _Host(
    isVisible: isVisible,
    onChildTap: onChildTap ?? () {},
    onBelowTap: onBelowTap ?? () {},
  ),
);

double _revealHeight(WidgetTester tester) =>
    tester.getSize(find.byType(Reveal)).height;

void main() {
  group('Reveal', () {
    testWidgets('hidden at the first build excludes the child from semantics', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();

      await _pumpHost(tester, isVisible: false);

      expect(find.bySemanticsLabel('revealed child'), findsNothing);
      handle.dispose();
    });

    testWidgets('visible at the first build exposes the child to semantics', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();

      await _pumpHost(tester, isVisible: true);

      expect(find.bySemanticsLabel('revealed child'), findsOneWidget);
      handle.dispose();
    });

    testWidgets(
      'hidden while still clipped lets taps pass to what lies below',
      (tester) async {
        var childTaps = 0;
        var belowTaps = 0;
        await _pumpHost(
          tester,
          isVisible: true,
          onChildTap: () => childTaps++,
          onBelowTap: () => belowTaps++,
        );
        await _pumpHost(
          tester,
          isVisible: false,
          onChildTap: () => childTaps++,
          onBelowTap: () => belowTaps++,
        );
        await tester.pump(const Duration(milliseconds: 50));

        await tester.tapAt(const Offset(40, 4));

        expect(childTaps, 0);
        expect(belowTaps, 1);
      },
    );

    testWidgets('visible receives taps on the child', (tester) async {
      var childTaps = 0;
      var belowTaps = 0;
      await _pumpHost(
        tester,
        isVisible: true,
        onChildTap: () => childTaps++,
        onBelowTap: () => belowTaps++,
      );

      await tester.tapAt(const Offset(40, 4));

      expect(childTaps, 1);
      expect(belowTaps, 0);
    });

    testWidgets(
      'visible at the first build shows the child without an animation',
      (tester) async {
        await _pumpHost(tester, isVisible: true);

        expect(_revealHeight(tester), _childHeight);
        expect(tester.hasRunningAnimations, isFalse);
      },
    );

    testWidgets('hidden at the first build takes no extent', (tester) async {
      await _pumpHost(tester, isVisible: false);

      expect(_revealHeight(tester), 0);
    });

    testWidgets('hiding takes part of its extent after 100 ms and none after '
        'the short duration', (tester) async {
      await _pumpHost(tester, isVisible: true);

      await _pumpHost(tester, isVisible: false);
      await tester.pump(const Duration(milliseconds: 100));

      expect(_revealHeight(tester), inExclusiveRange(0, _childHeight));

      await tester.pump(_mediumDuration);

      expect(_revealHeight(tester), 0);
    });

    testWidgets('showing grows the extent to the full child height', (
      tester,
    ) async {
      await _pumpHost(tester, isVisible: false);

      await _pumpHost(tester, isVisible: true);
      await tester.pump(const Duration(milliseconds: 100));

      expect(_revealHeight(tester), inExclusiveRange(0, _childHeight));

      await tester.pump(_mediumDuration);

      expect(_revealHeight(tester), _childHeight);
    });

    testWidgets('hiding under reduced motion takes no extent after one pump', (
      tester,
    ) async {
      disableAnimations(tester);
      await _pumpHost(tester, isVisible: true);

      await _pumpHost(tester, isVisible: false);
      await tester.pump();

      expect(_revealHeight(tester), 0);
    });

    testWidgets('showing under reduced motion takes the full extent after one '
        'pump', (tester) async {
      disableAnimations(tester);
      await _pumpHost(tester, isVisible: false);

      await _pumpHost(tester, isVisible: true);
      await tester.pump();

      expect(_revealHeight(tester), _childHeight);
    });

    testWidgets('clips the child only while it is sizing', (tester) async {
      await _pumpHost(tester, isVisible: false);

      await _pumpHost(tester, isVisible: true);
      await tester.pump(const Duration(milliseconds: 100));

      expect(_clipBehaviors(tester), [Clip.hardEdge]);

      await tester.pump(_mediumDuration);

      expect(_clipBehaviors(tester), [Clip.none]);
    });
  });
}

List<Clip> _clipBehaviors(WidgetTester tester) => [
  for (final clip in tester.widgetList<ClipRect>(
    find.descendant(of: find.byType(Reveal), matching: find.byType(ClipRect)),
  ))
    clip.clipBehavior,
];
