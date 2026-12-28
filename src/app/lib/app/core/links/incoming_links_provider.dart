import 'package:app_links/app_links.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'incoming_links_provider.g.dart';

/// Emits the link that started the app and every later one, unparsed, because
/// the text of a parsing error would repeat the link.
///
/// A function instead of a stream provider, whose state would hold the links
/// and appear in the log.
typedef IncomingLinks = Stream<String> Function();

@Riverpod(keepAlive: true)
IncomingLinks incomingLinks(Ref ref) =>
    () => AppLinks().stringLinkStream;
