import 'package:app_settings/app_settings.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_settings_opener_provider.g.dart';

typedef AppSettingsOpener = Future<void> Function();

@riverpod
AppSettingsOpener appSettingsOpener(Ref ref) => AppSettings.openAppSettings;
