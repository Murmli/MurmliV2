import 'package:app/app/features/shopping_list/models/sharing/invitation_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final secret = 'aZ09-_${'x' * 37}';
  final link = 'https://dev.murmli.de/invite#$secret';

  String? read(String text) =>
      invitationSecretOf(text, invitationLinks: Uri.https('dev.murmli.de'));

  test('a link of the environment yields its secret, also with whitespace '
      'around it', () {
    expect(read(link), secret);
    expect(read(' \n$link\n '), secret);
  });

  final rejected = {
    'an empty text': '',
    'a text that is no address': 'http://[',
    'the secret alone': secret,
    'a link without encryption': link.replaceFirst('https', 'http'),
    'a foreign host': link.replaceFirst('dev.murmli.de', 'murmli.example'),
    'a host that only starts like ours': link.replaceFirst('.de', '.de.evil'),
    'another port': link.replaceFirst('.de/', '.de:8443/'),
    'a user name before the host': link.replaceFirst('dev.', 'anna@dev.'),
    'an invitation into a subscription': link.replaceFirst('invite', 'family'),
    'a path below the invitation': link.replaceFirst('invite', 'invite/more'),
    'a missing fragment': 'https://dev.murmli.de/invite',
    'a secret that is too short': link.substring(0, link.length - 1),
    'a secret that is too long': '${link}x',
    'a secret with a foreign character': link.replaceFirst('_', '%'),
  };
  for (final MapEntry(key: description, value: text) in rejected.entries) {
    test('$description yields no secret', () {
      expect(read(text), isNull);
    });
  }
}
