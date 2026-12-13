import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../lifecycle/app_foreground_provider.dart';
import '../logging/talker_provider.dart';

part 'accessibility_action_timeout_provider.g.dart';

const _accessibilityChannel = MethodChannel('de.murmli.app/accessibility');

/// The system's time to take action, `null` while unknown or unavailable.
@Riverpod(keepAlive: true)
class AccessibilityActionTimeout extends _$AccessibilityActionTimeout {
  @override
  Duration? build() {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    ref.listen(appForegroundProvider, (_, foreground) {
      if (foreground) {
        unawaited(_load());
      }
    });
    unawaited(_load());
    return null;
  }

  Future<void> _load() async {
    final int? milliseconds;
    try {
      milliseconds = await _accessibilityChannel.invokeMethod<int>(
        'actionTimeout',
      );
    } on PlatformException catch (exception, stackTrace) {
      _warn(exception, stackTrace);
      return;
    } on MissingPluginException catch (exception, stackTrace) {
      _warn(exception, stackTrace);
      return;
    }
    if (ref.mounted) {
      state = milliseconds == null
          ? null
          : Duration(milliseconds: milliseconds);
    }
  }

  void _warn(Exception exception, StackTrace stackTrace) {
    if (ref.mounted) {
      ref
          .read(talkerProvider)
          .warning(
            'Reading the action timeout of the system failed',
            exception,
            stackTrace,
          );
    }
  }
}
