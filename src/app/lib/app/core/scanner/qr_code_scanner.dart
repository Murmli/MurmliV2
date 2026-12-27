import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Reads QR codes for one screen, which shows [controller] in a
/// `MobileScanner` and disposes this object.
///
/// Starting and stopping run one after the other: the package ignores a stop
/// during a start, and a second start during the first one throws.
class QrCodeScanner {
  final controller = MobileScannerController(
    autoStart: false,
    formats: const [BarcodeFormat.qrCode],
  );

  final _startError = ValueNotifier<MobileScannerErrorCode?>(null);

  var _isWanted = false;
  var _isSettling = false;
  var _isDisposed = false;

  /// Why the last start failed, `null` from the next start on. The value of
  /// [controller] loses its error as soon as the device rotates.
  ValueListenable<MobileScannerErrorCode?> get startError => _startError;

  /// Asks for the camera permission if it is missing. After a failure only
  /// another call tries again.
  void start() {
    _isWanted = true;
    unawaited(_settle());
  }

  void stop() {
    _isWanted = false;
    unawaited(_settle());
  }

  void dispose() {
    _isDisposed = true;
    unawaited(controller.dispose());
    _startError.dispose();
  }

  Future<void> _settle() async {
    if (_isSettling) {
      return;
    }
    _isSettling = true;
    try {
      while (!_isDisposed && controller.value.isRunning != _isWanted) {
        if (_isWanted) {
          _startError.value = null;
          await controller.start();
          final errorCode = controller.value.error?.errorCode;
          if (errorCode != null && !_isDisposed) {
            _startError.value = errorCode;
            _isWanted = false;
          }
        } else {
          await controller.stop();
        }
      }
    } on MobileScannerException {
      // Thrown only when the scanner was disposed before its widget appeared.
    } finally {
      _isSettling = false;
    }
  }
}
