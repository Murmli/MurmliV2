final _secretPattern = RegExp(r'^[A-Za-z0-9_-]{43}$');

/// The secret of an invitation link in [text], `null` when it is none. Never
/// throws, because the text of an error could carry the link into a report.
String? invitationSecretOf(String text, {required Uri invitationLinks}) {
  final link = Uri.tryParse(text.trim());
  if (link == null ||
      link.scheme != invitationLinks.scheme ||
      link.host != invitationLinks.host ||
      link.port != invitationLinks.port ||
      link.userInfo.isNotEmpty ||
      link.path != '/invite' ||
      !_secretPattern.hasMatch(link.fragment)) {
    return null;
  }
  return link.fragment;
}
