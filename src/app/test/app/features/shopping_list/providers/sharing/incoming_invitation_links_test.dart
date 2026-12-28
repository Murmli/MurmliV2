import 'dart:async';

import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/logging/talker_provider.dart';
import 'package:app/app/core/router/app_router.dart';
import 'package:app/app/features/onboarding/onboarding_page.dart';
import 'package:app/app/features/shopping_list/providers/sharing/incoming_invitation_links_provider.dart';
import 'package:app/app/features/shopping_list/providers/sharing/pending_invitation_provider.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../helpers/page_stack.dart';
import '../../../../../helpers/preferences.dart';
import '../../../../../helpers/provider_container.dart';
import '../../../../../helpers/pump/pump_app.dart';
import '../../../../../helpers/shopping_list/invitations.dart';
import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  final translations = AppLocale.de.buildSync().shoppingList.sharing.join;
  final invitationText = find.text(
    translations.invitation(owner: 'Anna', list: 'Wocheneinkauf'),
  );
  late StreamController<String> links;
  late FakeInvitationServer server;

  setUp(() {
    links = StreamController();
    server = FakeInvitationServer();
  });

  Future<ProviderContainer> startApp(
    WidgetTester tester, {
    Account? signedInAccount = shoppingListTestAccount,
  }) => pumpApp(
    tester,
    signedInAccount: signedInAccount,
    incomingLinks: links.stream,
    respondFromApi: server.respond,
    overrides: [inBackground],
  );

  Future<void> openLink(WidgetTester tester, String link) async {
    links.add(link);
    await settleJoining(tester);
  }

  void expectOnePreview(ProviderContainer container) {
    expect(invitationText, findsOneWidget);
    expect(pageStackOf(container), [HomeRoute.name, JoinListRoute.name]);
    expect(server.countOf(joinPath), 0);
  }

  testWidgets('a link that starts the app opens its preview once', (
    tester,
  ) async {
    links.add(invitationLink);

    final container = await startApp(tester);
    await settleJoining(tester);

    expectOnePreview(container);
    expect(server.countOf(previewPath), 1);
  });

  testWidgets('a link that starts the app of a signed-out person waits for '
      'the sign-in', (tester) async {
    links.add(invitationLink);

    final container = await startApp(tester, signedInAccount: null);

    expect(find.byType(OnboardingPage), findsOneWidget);
    expect(container.read(pendingInvitationProvider)?.secret, invitationSecret);
  });

  testWidgets('a link opens its preview once in the running app, also when it '
      'is delivered again', (tester) async {
    final container = await startApp(tester);

    await openLink(tester, invitationLink);
    await openLink(tester, invitationLink);

    expectOnePreview(container);
    expect(server.countOf(previewPath), 1);
  });

  testWidgets('a link opened again after its invitation was left asks again '
      'and joins nothing', (tester) async {
    final container = await startApp(tester);
    await openLink(tester, invitationLink);
    await tester.tap(find.text(translations.cancel));
    await settleJoining(tester);
    expect(pageStackOf(container), [HomeRoute.name]);

    await openLink(tester, invitationLink);

    expectOnePreview(container);
  });

  testWidgets('a foreign or broken link changes nothing', (tester) async {
    final container = await startApp(tester);

    for (final link in [
      'https://example.org/invite#$invitationSecret',
      'https://dev.murmli.de/invite',
      'https://dev.murmli.de/invite#${invitationSecret.substring(1)}',
      'https://dev.murmli.de:port/invite#$invitationSecret',
    ]) {
      await openLink(tester, link);

      expect(container.read(pendingInvitationProvider), isNull, reason: link);
      expect(pageStackOf(container), [HomeRoute.name], reason: link);
    }
  });

  testWidgets('another link replaces the shown invitation', (tester) async {
    final container = await startApp(tester);
    await openLink(tester, invitationLink);
    server.preview = (_) async => invitationPreview(listName: 'Party');

    await openLink(tester, otherInvitationLink);

    expect(
      find.text(translations.invitation(owner: 'Anna', list: 'Party')),
      findsOneWidget,
    );
    expect(pageStackOf(container), [HomeRoute.name, JoinListRoute.name]);
    expect(server.countOf(joinPath), 0);
  });

  test('a failed delivery stays out of the log with its content, and the next '
      'link still counts', () async {
    final container = createContainer(
      await createPreferences(),
      incomingLinks: links.stream,
    )..read(incomingInvitationLinksProvider);

    links
      ..addError(PlatformException(code: 'error', message: invitationLink))
      ..add(otherInvitationLink);
    await pumpEventQueue();

    final log = container
        .read(talkerProvider)
        .history
        .map((entry) => entry.generateTextMessage())
        .join('\n');
    expect(log, contains('Receiving a link'));
    expect(log, isNot(contains(invitationSecret)));
    expect(
      container.read(pendingInvitationProvider)?.secret,
      otherInvitationSecret,
    );
  });
}
