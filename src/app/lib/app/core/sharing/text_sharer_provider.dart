import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:share_plus/share_plus.dart';

part 'text_sharer_provider.g.dart';

/// Opens the share menu of the system with a text and returns whether that
/// worked. The menu points at `origin`, in global coordinates, on an iPad.
typedef TextSharer = Future<bool> Function(String text, {Rect? origin});

@riverpod
TextSharer textSharer(Ref ref) => _shareText;

Future<bool> _shareText(String text, {Rect? origin}) async {
  try {
    await SharePlus.instance.share(
      // As a link iOS would load its page for a preview.
      ShareParams(text: text, sharePositionOrigin: origin),
    );
    return true;
  } on PlatformException {
    // Not logged, because its text could contain the shared one.
    return false;
  }
}
