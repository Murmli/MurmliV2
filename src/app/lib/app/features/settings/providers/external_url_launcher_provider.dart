import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:url_launcher/url_launcher.dart';

part 'external_url_launcher_provider.g.dart';

/// Completes with false or throws when no app on the device opens [uri].
typedef ExternalUrlLauncher = Future<bool> Function(Uri uri);

@riverpod
ExternalUrlLauncher externalUrlLauncher(Ref ref) =>
    (uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
