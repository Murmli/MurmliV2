import 'dart:async';

import 'package:app/app/core/account_profile/account_profile.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/router/app_router.dart';
import 'package:app/app/features/onboarding/display_name_page.dart';
import 'package:app/app/features/onboarding/onboarding_page.dart';
import 'package:app/app/features/shopping_list/join_list_page.dart';
import 'package:app/app/features/shopping_list/providers/sharing/pending_invitation_provider.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/account_profiles.dart';
import '../../../../../helpers/authentication.dart';
import '../../../../../helpers/page_stack.dart';
import '../../../../../helpers/pump/pump_app.dart';
import '../../../../../helpers/shopping_list/invitations.dart';
import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  final germanTranslations = AppLocale.de.buildSync();
  final invitationText = find.text(
    germanTranslations.shoppingList.sharing.join.invitation(
      owner: 'Anna',
      list: 'Wocheneinkauf',
    ),
  );

  ResponseBody user({required bool isNameConfirmed}) => jsonResponse({
    'id': accountId,
    'displayName': 'Murmli 1',
    'displayNameConfirmed': isNameConfirmed,
  });

  /// Answers the profile requests of the sign-in and the name step, the rest
  /// comes from [server].
  Future<ResponseBody> Function(RequestOptions) withNewAccount(
    FakeInvitationServer server,
  ) =>
      (request) async => switch (request.uri.path) {
        '/v1/users/me' => user(isNameConfirmed: false),
        '/v1/users/me/display-name' => user(isNameConfirmed: true),
        _ => await server.respond(request),
      };

  Future<ProviderContainer> pumpSignedIn(
    WidgetTester tester,
    FakeInvitationServer server, {
    AccountProfile profile = confirmedProfile,
    bool networkAvailable = true,
  }) async {
    final container = await pumpApp(
      tester,
      signedInAccount: shoppingListTestAccount,
      profile: profile,
      networkAvailable: networkAvailable,
      overrides: [inBackground],
    );
    recordAuthenticationRequests(
      container,
      respondFromApi: withNewAccount(server),
    );
    return container;
  }

  testWidgets('an invitation received before the sign-in is shown after the '
      'sign-in and the name step', (tester) async {
    final server = FakeInvitationServer();
    final container = await pumpApp(
      tester,
      flavor: Flavor.local,
      overrides: [inBackground],
    );
    recordAuthenticationRequests(
      container,
      respondFromApi: withNewAccount(server),
    );
    await receiveInvitation(tester, container);
    expect(find.byType(OnboardingPage), findsOneWidget);

    final onboarding = germanTranslations.onboarding;
    await tester.tap(find.text(onboarding.getStarted));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, onboarding.emailSignIn.email),
      signInEmail,
    );
    await tester.enterText(
      find.widgetWithText(TextField, onboarding.emailSignIn.password),
      signInPassword,
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(DisplayNamePage), findsOneWidget);
    expect(server.countOf(previewPath), 0);
    await tester.tap(find.byType(FilledButton));
    await settleJoining(tester);

    expect(invitationText, findsOneWidget);
    expect(pageStackOf(container), [HomeRoute.name, JoinListRoute.name]);
  });

  testWidgets('a name step that interrupts the page keeps the invitation, and '
      'the page returns after it', (tester) async {
    final server = FakeInvitationServer();
    final container = await pumpSignedIn(
      tester,
      server,
      profile: unconfirmedProfile,
      networkAvailable: false,
    );
    await receiveInvitation(tester, container);
    expect(pageStackOf(container), [HomeRoute.name, JoinListRoute.name]);

    container.read(networkAvailableProvider.notifier).state = true;
    await settleJoining(tester);
    expect(pageStackOf(container), [DisplayNameRoute.name]);
    expect(server.countOf(previewPath), 0);
    await tester.tap(find.byType(FilledButton));
    await settleJoining(tester);

    expect(invitationText, findsOneWidget);
    expect(pageStackOf(container), [HomeRoute.name, JoinListRoute.name]);
  });

  testWidgets('two invitations at once open the page once', (tester) async {
    final server = FakeInvitationServer();
    final container = await pumpSignedIn(tester, server);

    container.read(pendingInvitationProvider.notifier).receive(invitationLink);
    await receiveInvitation(tester, container, otherInvitationLink);

    expect(pageStackOf(container), [HomeRoute.name, JoinListRoute.name]);
    expect(server.requests.last.data, {'secret': otherInvitationSecret});
  });

  testWidgets('an answer after the session ended leads nowhere', (
    tester,
  ) async {
    final answer = Completer<ResponseBody>();
    final server = FakeInvitationServer()..preview = ((_) => answer.future);
    final container = await pumpSignedIn(tester, server);
    await receiveInvitation(tester, container);
    expect(server.countOf(previewPath), 1);

    unawaited(container.read(signedInAccountProvider.notifier).signOut());
    await settleJoining(tester);
    answer.complete(invitationPreview(isMember: true));
    await settleJoining(tester);

    expect(pageStackOf(container), [OnboardingRoute.name]);
    expect(server.countOf(joinPath), 0);
    expect(container.read(pendingInvitationProvider), isNull);
  });

  testWidgets('an answer while the page still leaves after the end of the '
      'session leads nowhere', (tester) async {
    final answer = Completer<ResponseBody>();
    final server = FakeInvitationServer()..preview = ((_) => answer.future);
    final container = await pumpSignedIn(tester, server);
    await receiveInvitation(tester, container);

    await tester.runAsync(
      container.read(signedInAccountProvider.notifier).signOut,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(JoinListPage), findsOneWidget);
    answer.complete(invitationPreview(isMember: true));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.byType(JoinListPage), findsOneWidget);
    await settleJoining(tester);

    expect(tester.takeException(), isNull);
    expect(pageStackOf(container), [OnboardingRoute.name]);
    expect(server.countOf(joinPath), 0);
  });
}
