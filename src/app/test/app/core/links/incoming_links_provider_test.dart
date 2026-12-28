import 'package:app/app/core/links/incoming_links_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a malformed link arrives as text instead of an error that repeats '
      'it', () async {
    const malformedLink = 'https://dev.murmli.de:port/invite#secret';
    expect(() => Uri.parse(malformedLink), throwsFormatException);
    const channel = EventChannel('com.llfbandit.app_links/events');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockStreamHandler(
            channel,
            MockStreamHandler.inline(
              onListen: (_, events) => events.success(malformedLink),
            ),
          );
    addTearDown(() => messenger.setMockStreamHandler(channel, null));

    final links = ProviderContainer.test().read(incomingLinksProvider)();

    expect(await links.first, malformedLink);
  });
}
