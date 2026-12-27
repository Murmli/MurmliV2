import 'package:app/app/core/sharing/text_sharer_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dev.fluttercommunity.plus/share');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  TextSharer shareText() => ProviderContainer.test().read(textSharerProvider);

  test('hands a link over as text, with the place of the button', () async {
    final arguments = <Object?>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      arguments.add(call.arguments);
      return 'dismissed';
    });

    final hasOpened = await shareText()(
      'https://example.com',
      origin: const Rect.fromLTWH(1, 2, 3, 4),
    );

    expect(hasOpened, isTrue);
    expect(arguments, [
      {
        'text': 'https://example.com',
        'originX': 1.0,
        'originY': 2.0,
        'originWidth': 3.0,
        'originHeight': 4.0,
      },
    ]);
  });

  test('reports a share menu that does not open', () async {
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'error'),
    );

    expect(await shareText()('https://example.com'), isFalse);
  });
}
