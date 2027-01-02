import 'dart:async';

import 'package:app/app/ui_kit/components/dialogs/confirmation_dialog.dart';
import 'package:app/app/ui_kit/components/dialogs/text_input_dialog.dart';
import 'package:app/app/ui_kit/components/sheets/bottom_sheet_frame.dart';
import 'package:app/app/ui_kit/components/sheets/overlay_route_settings.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

const _overlayName = 'tag';
const _overlaySettings = RouteSettings(name: _overlayName);

class _VisibilityProbe extends StatelessWidget {
  const _VisibilityProbe(this.observed);

  final List<bool> observed;

  @override
  Widget build(BuildContext context) {
    observed.add(ModalRoute.of(context)?.isCurrent ?? false);
    return const Text('home');
  }
}

NavigatorState _rootNavigator(WidgetTester tester) =>
    Navigator.of(tester.element(find.byType(Scaffold)), rootNavigator: true);

BuildContext _homeContext(WidgetTester tester) =>
    tester.element(find.byType(Scaffold));

Future<void> _pumpHome(WidgetTester tester, [List<bool>? observed]) =>
    pumpComponent(tester, _VisibilityProbe(observed ?? <bool>[]));

Future<void> _openTaggedSheet(WidgetTester tester) async {
  unawaited(
    showAppBottomSheet<void>(
      _homeContext(tester),
      routeSettings: _overlaySettings,
      builder: (_, _) => const BottomSheetFrame(child: Text('tagged sheet')),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openNestedSheetFromTaggedSheet(WidgetTester tester) async {
  late BuildContext sheetContext;
  unawaited(
    showAppBottomSheet<void>(
      _homeContext(tester),
      routeSettings: _overlaySettings,
      builder: (context, _) {
        sheetContext = context;
        return const BottomSheetFrame(child: Text('tagged sheet'));
      },
    ),
  );
  await tester.pumpAndSettle();
  unawaited(
    showAppBottomSheet<void>(
      sheetContext,
      builder: (_, _) => const BottomSheetFrame(child: Text('nested sheet')),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('overlay route names', () {
    testWidgets('a dialog opened from inside a named sheet inherits the name', (
      tester,
    ) async {
      await _pumpHome(tester);
      late BuildContext sheetContext;
      unawaited(
        showAppBottomSheet<void>(
          _homeContext(tester),
          routeSettings: _overlaySettings,
          builder: (context, _) {
            sheetContext = context;
            return const BottomSheetFrame(child: Text('tagged sheet'));
          },
        ),
      );
      await tester.pumpAndSettle();

      unawaited(
        showConfirmationDialog(
          sheetContext,
          icon: Symbols.delete_rounded,
          title: 'Title',
          message: 'Message',
          cancelLabel: 'Cancel',
          confirmLabel: 'Confirm',
        ),
      );
      await tester.pumpAndSettle();

      final route = ModalRoute.of(tester.element(find.text('Message')));
      expect(route?.settings.name, _overlayName);
    });

    testWidgets('a dialog opened from a plain page has no name', (
      tester,
    ) async {
      await _pumpHome(tester);

      unawaited(
        showTextInputDialog(
          _homeContext(tester),
          title: 'Title',
          label: 'Label',
          confirmLabel: 'Confirm',
          cancelLabel: 'Cancel',
          maxLength: 20,
        ),
      );
      await tester.pumpAndSettle();

      final route = ModalRoute.of(tester.element(find.text('Title')));
      expect(route?.settings.name, isNull);
    });
  });

  group('closeNamedOverlays', () {
    testWidgets('closes a named sheet and the sheet opened from inside it', (
      tester,
    ) async {
      final observed = <bool>[];
      await _pumpHome(tester, observed);
      await _openNestedSheetFromTaggedSheet(tester);

      closeNamedOverlays(_rootNavigator(tester), _overlayName);
      await tester.pumpAndSettle();

      expect(find.text('tagged sheet'), findsNothing);
      expect(find.text('nested sheet'), findsNothing);
      expect(observed.last, isTrue);
    });

    testWidgets('closes a named dialog', (tester) async {
      await _pumpHome(tester);
      final result = showConfirmationDialog(
        _homeContext(tester),
        icon: Symbols.delete_rounded,
        title: 'Title',
        message: 'Message',
        cancelLabel: 'Cancel',
        confirmLabel: 'Confirm',
        routeSettings: _overlaySettings,
      );
      await tester.pumpAndSettle();

      closeNamedOverlays(_rootNavigator(tester), _overlayName);
      await tester.pumpAndSettle();

      expect(await result, isFalse);
      expect(find.text('Message'), findsNothing);
    });

    testWidgets('leaves a sheet under a pushed page open', (tester) async {
      await _pumpHome(tester);
      await _openTaggedSheet(tester);
      unawaited(
        _rootNavigator(tester).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('settings')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      closeNamedOverlays(_rootNavigator(tester), _overlayName);
      await tester.pumpAndSettle();

      expect(find.text('settings'), findsOneWidget);
      expect(find.text('tagged sheet', skipOffstage: false), findsOneWidget);
    });

    testWidgets('leaves an unnamed dialog open', (tester) async {
      await _pumpHome(tester);
      unawaited(
        showTextInputDialog(
          _homeContext(tester),
          title: 'Title',
          label: 'Label',
          confirmLabel: 'Confirm',
          cancelLabel: 'Cancel',
          maxLength: 20,
        ),
      );
      await tester.pumpAndSettle();

      closeNamedOverlays(_rootNavigator(tester), _overlayName);
      await tester.pumpAndSettle();

      expect(find.text('Title'), findsOneWidget);
    });

    testWidgets('never pops a page route carrying the name', (tester) async {
      await _pumpHome(tester);
      unawaited(
        _rootNavigator(tester).push<void>(
          MaterialPageRoute<void>(
            settings: _overlaySettings,
            builder: (_) => const Scaffold(body: Text('named page')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      closeNamedOverlays(_rootNavigator(tester), _overlayName);
      await tester.pumpAndSettle();

      expect(find.text('named page'), findsOneWidget);
    });
  });

  testWidgets('closeAllOverlays closes named and unnamed sheets and dialogs '
      'above the current page', (tester) async {
    await _pumpHome(tester);
    unawaited(
      _rootNavigator(tester).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('settings')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openTaggedSheet(tester);
    final result = showConfirmationDialog(
      _homeContext(tester),
      icon: Symbols.delete_rounded,
      title: 'Title',
      message: 'Message',
      cancelLabel: 'Cancel',
      confirmLabel: 'Confirm',
    );
    await tester.pumpAndSettle();

    closeAllOverlays(_rootNavigator(tester));
    await tester.pumpAndSettle();

    expect(await result, isFalse);
    expect(find.text('tagged sheet'), findsNothing);
    expect(find.text('settings'), findsOneWidget);
  });
}
