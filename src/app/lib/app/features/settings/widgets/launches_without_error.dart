import '../providers/external_url_launcher_provider.dart';

Future<bool> launchesWithoutError(ExternalUrlLauncher launch, Uri uri) async {
  try {
    return await launch(uri);
  } on Exception {
    return false;
  }
}
