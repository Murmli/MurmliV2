import 'dart:async';

import 'package:app/app/ui_kit/components/dialogs/confirmation/async_confirmation_dialog.dart';
import 'package:app/app/ui_kit/components/notices/inline_notice.dart';
import 'package:app/app/ui_kit/components/sheets/overlay_route_settings.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/pump/pump_dialog_host.dart';

typedef _State = ({bool canCancel, String? progressText, String? error});

const _confirm = 'Verlassen';
const _cancel = 'Abbrechen';
const _asking = (canCancel: true, progressText: null, error: null);

void main() {
  late ValueNotifier<_State> state;
  late int confirmations;
  late int closings;
  late VoidCallback closeDialog;
  late BuildContext host;
  final dialog = find.byType(AsyncConfirmationDialog);

  Future<void> openDialog(WidgetTester tester) async {
    state = ValueNotifier(_asking);
    addTearDown(state.dispose);
    confirmations = 0;
    closings = 0;
    host = await pumpDialogHost(tester);
    unawaited(
      showAsyncConfirmationDialog(
        host,
        routeSettings: const RouteSettings(name: 'overlay'),
        onClosing: () => closings++,
        builder: (_, close) {
          closeDialog = close;
          return ValueListenableBuilder(
            valueListenable: state,
            builder: (_, value, _) => AsyncConfirmationDialog(
              icon: Symbols.logout_rounded,
              title: 'Liste verlassen?',
              message: 'Sie verschwindet.',
              cancelLabel: _cancel,
              confirmLabel: _confirm,
              onConfirm: () => confirmations++,
              onCancel: value.canCancel ? close : null,
              progressText: value.progressText,
              notice: value.error == null
                  ? null
                  : InlineNotice(
                      icon: Symbols.error_rounded,
                      title: value.error!,
                    ),
            ),
          );
        },
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('stays open after confirming, shows the progress and cannot be '
      'confirmed again', (tester) async {
    await openDialog(tester);
    await tester.tap(find.text(_confirm));
    expect(confirmations, 1);

    state.value = (canCancel: true, progressText: 'Läuft …', error: null);
    await tester.pump();
    await tester.tap(find.byType(FilledButton));

    expect(confirmations, 1);
    expect(find.text('Läuft …'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.text(_cancel));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(dialog, findsNothing);
  });

  testWidgets('without onCancel neither the button, the barrier nor the back '
      'gesture closes it', (tester) async {
    await openDialog(tester);
    state.value = (canCancel: false, progressText: 'Läuft …', error: null);
    await tester.pump();

    await tester.tap(find.text(_cancel));
    await tester.tapAt(const Offset(5, 5));
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));

    expect(dialog, findsOneWidget);
    expect(closings, 0);
  });

  testWidgets('shows why it did not work out and can be confirmed again', (
    tester,
  ) async {
    await openDialog(tester);

    state.value = (canCancel: true, progressText: null, error: 'Kein Netz');
    await tester.pumpAndSettle();
    expect(find.text('Kein Netz'), findsOneWidget);
    await tester.tap(find.text(_confirm));

    expect(confirmations, 1);
  });

  final waysToClose = <String, Future<void> Function(WidgetTester tester)>{
    'the button': (tester) => tester.tap(find.text(_cancel)),
    'the barrier': (tester) => tester.tapAt(const Offset(5, 5)),
    'its close, called twice': (_) async {
      closeDialog();
      closeDialog();
    },
    'closing the named overlays while it is blocked': (tester) async {
      state.value = (canCancel: false, progressText: 'Läuft …', error: null);
      await tester.pump();
      closeNamedOverlays(Navigator.of(host), 'overlay');
    },
  };
  for (final MapEntry(key: way, value: closeIt) in waysToClose.entries) {
    testWidgets('$way closes only the dialog and reports it at once', (
      tester,
    ) async {
      await openDialog(tester);

      await closeIt(tester);
      await tester.pump();
      expect(closings, 1);
      await tester.pump(const Duration(seconds: 1));

      expect(dialog, findsNothing);
      expect(find.byType(Scaffold), findsOneWidget);
      expect(closings, 1);
    });
  }
}
