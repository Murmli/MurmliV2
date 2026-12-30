import 'dart:async';

import 'package:app/app/ui_kit/components/lists/list_entry.dart';
import 'package:app/app/ui_kit/components/sheets/bottom_sheet_frame.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';
import '../../../../helpers/pump/pump_dialog_host.dart';
import '../../../../helpers/reduced_motion.dart';

const _windowHeight = 600.0;

void _useWindow(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(800, _windowHeight)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Widget _tallContent() => const SizedBox(height: 2000);

class _FrameConstraints {
  double? availableHeight;
}

Widget _recordingFrame(
  _FrameConstraints recorded,
  BottomSheetHeight height,
  Widget child,
) => LayoutBuilder(
  builder: (context, constraints) {
    recorded.availableHeight = constraints.maxHeight;
    return BottomSheetFrame(height: height, child: child);
  },
);

double _frameHeight(WidgetTester tester) =>
    tester.getSize(find.byType(BottomSheetFrame)).height;

Finder _nearestAround(Finder finder, Type type) =>
    find.ancestor(of: finder, matching: find.byType(type)).first;

void main() {
  group('showAppBottomSheet', () {
    testWidgets('closing with a value completes the future with it', (
      tester,
    ) async {
      late ValueChanged<String?> close;
      final result = showAppBottomSheet<String>(
        await pumpDialogHost(tester),
        builder: (context, closeSheet) {
          close = closeSheet;
          return const BottomSheetFrame(title: 'Titel', child: Text('Inhalt'));
        },
      );
      await tester.pumpAndSettle();

      close('Wert');
      await tester.pumpAndSettle();

      expect(await result, 'Wert');
      expect(find.byType(BottomSheetFrame), findsNothing);
    });

    testWidgets('tapping the scrim completes the future with null', (
      tester,
    ) async {
      final result = showAppBottomSheet<String>(
        await pumpDialogHost(tester),
        builder: (context, close) =>
            const BottomSheetFrame(child: Text('Inhalt')),
      );
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(await result, isNull);
      expect(find.byType(BottomSheetFrame), findsNothing);
    });

    testWidgets('the back action completes the future with null', (
      tester,
    ) async {
      final result = showAppBottomSheet<String>(
        await pumpDialogHost(tester),
        builder: (context, close) =>
            const BottomSheetFrame(child: Text('Inhalt')),
      );
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(await result, isNull);
      expect(find.byType(BottomSheetFrame), findsNothing);
    });

    testWidgets('a sheet opened inside a nested navigator lives on the root '
        'navigator', (tester) async {
      final nestedKey = GlobalKey<NavigatorState>();
      NavigatorState? sheetNavigator;
      NavigatorState? rootNavigator;
      await pumpComponent(
        tester,
        Navigator(
          key: nestedKey,
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => const Text('nested home'),
          ),
        ),
      );
      unawaited(
        showAppBottomSheet<void>(
          tester.element(find.text('nested home')),
          builder: (sheetContext, close) {
            sheetNavigator = Navigator.of(sheetContext);
            rootNavigator = Navigator.of(sheetContext, rootNavigator: true);
            return const BottomSheetFrame(child: Text('Inhalt'));
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(sheetNavigator, same(rootNavigator));
      expect(sheetNavigator, isNot(same(nestedKey.currentState)));
    });

    testWidgets('two close calls in one frame complete the future once and '
        'leave the route below in place', (tester) async {
      late ValueChanged<String?> close;
      final result = showAppBottomSheet<String>(
        await pumpDialogHost(tester),
        builder: (context, closeSheet) {
          close = closeSheet;
          return const BottomSheetFrame(child: Text('Inhalt'));
        },
      );
      await tester.pumpAndSettle();

      close('first');
      close('second');
      await tester.pumpAndSettle();

      expect(await result, 'first');
      expect(find.byType(Scaffold), findsOneWidget);
    });
  });

  group('BottomSheetFrame', () {
    testWidgets('capped limits the height to 0.6 of the window height', (
      tester,
    ) async {
      _useWindow(tester);
      final recorded = _FrameConstraints();
      unawaited(
        showAppBottomSheet<void>(
          await pumpDialogHost(tester),
          builder: (context, close) => _recordingFrame(
            recorded,
            BottomSheetHeight.capped,
            _tallContent(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(recorded.availableHeight, greaterThan(0.6 * _windowHeight));
      expect(_frameHeight(tester), 0.6 * _windowHeight);
    });

    testWidgets('capped leaves room for title and actions in a low window', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(667, 375)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      unawaited(
        showAppBottomSheet<void>(
          await pumpDialogHost(tester),
          builder: (context, close) => const BottomSheetFrame(
            title: 'Title',
            height: BottomSheetHeight.capped,
            actions: SizedBox(height: 160),
            child: Text('Content'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Content').hitTestable(), findsOneWidget);
    });

    testWidgets('capped scrolls its actions with the content above a '
        'keyboard in a low window', (tester) async {
      tester.view
        ..physicalSize = const Size(667, 375)
        ..devicePixelRatio = 1
        ..viewInsets = const FakeViewPadding(bottom: 200);
      addTearDown(tester.view.reset);
      unawaited(
        showAppBottomSheet<void>(
          await pumpDialogHost(tester),
          builder: (context, close) => BottomSheetFrame(
            title: 'Title',
            height: BottomSheetHeight.capped,
            actions: FilledButton(onPressed: () {}, child: const Text('Ok')),
            child: const SizedBox(height: 300),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Ok').hitTestable(), findsNothing);
      await tester.ensureVisible(find.text('Ok'));
      await tester.pumpAndSettle();
      expect(find.text('Ok').hitTestable(), findsOneWidget);
    });

    testWidgets('switching from capped to fit content is final after one '
        'pump under reduced motion', (tester) async {
      _useWindow(tester);
      disableAnimations(tester);
      final height = ValueNotifier(BottomSheetHeight.capped);
      addTearDown(height.dispose);
      final recorded = _FrameConstraints();
      unawaited(
        showAppBottomSheet<void>(
          await pumpDialogHost(tester),
          builder: (context, close) => ValueListenableBuilder(
            valueListenable: height,
            builder: (context, value, _) =>
                _recordingFrame(recorded, value, _tallContent()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(_frameHeight(tester), 0.6 * _windowHeight);

      height.value = BottomSheetHeight.fitContent;
      await tester.pump();

      expect(_frameHeight(tester), recorded.availableHeight);
    });

    testWidgets('the actions stay above an open keyboard', (tester) async {
      _useWindow(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      unawaited(
        showAppBottomSheet<void>(
          await pumpDialogHost(tester),
          builder: (context, close) => BottomSheetFrame(
            actions: FilledButton(onPressed: () {}, child: const Text('Ok')),
            child: const Text('Inhalt'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getBottomLeft(find.byType(FilledButton)).dy,
        lessThanOrEqualTo(_windowHeight - 300),
      );
    });

    testWidgets('both actions are 48 high', (tester) async {
      unawaited(
        showAppBottomSheet<void>(
          await pumpDialogHost(tester),
          builder: (context, close) => BottomSheetFrame(
            actions: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FilledButton(onPressed: () {}, child: const Text('Ok')),
                OutlinedButton(onPressed: () {}, child: const Text('Nein')),
              ],
            ),
            child: const Text('Inhalt'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.getSize(find.byType(FilledButton)).height, 48);
      expect(tester.getSize(find.byType(OutlinedButton)).height, 48);
    });

    for (final (description, actions) in [
      ('without actions', null),
      ('with actions', const SizedBox(height: 48)),
    ]) {
      testWidgets('$description the ink of a row scrolls and is clipped with '
          'the row', (tester) async {
        unawaited(
          showAppBottomSheet<void>(
            await pumpDialogHost(tester),
            builder: (context, close) => BottomSheetFrame(
              actions: actions,
              child: const ListTile(title: Text('Row')),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final row = find.byType(ListTile);
        final inkSurface = _nearestAround(row, Material);

        expect(
          Scrollable.maybeOf(tester.element(inkSurface)),
          same(Scrollable.of(tester.element(row))),
        );
      });

      testWidgets('$description the ink of a menu entry is not cut at the '
          'sides', (tester) async {
        unawaited(
          showAppBottomSheet<void>(
            await pumpDialogHost(tester),
            builder: (context, close) => BottomSheetFrame(
              actions: actions,
              child: const ListEntry(
                icon: Symbols.edit_rounded,
                title: 'Entry',
                variant: ListEntryVariant.menu,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final entry = find.byType(ListTile);
        final ink = tester.getRect(entry);

        for (final clip in [Material, SingleChildScrollView]) {
          final bounds = tester.getRect(_nearestAround(entry, clip));
          expect(bounds.expandToInclude(ink), bounds, reason: '$clip');
        }
      });
    }

    test('a title together with a header is rejected', () {
      expect(
        () => BottomSheetFrame(
          title: 'Titel',
          header: const Text('Kopf'),
          child: const SizedBox(),
        ),
        throwsAssertionError,
      );
    });
  });
}
