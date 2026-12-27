import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
// The controller listens to the orientation only on this implementation.
// ignore: implementation_imports
import 'package:mobile_scanner/src/method_channel/mobile_scanner_method_channel.dart';

/// The camera of the device behind the real controller and widget.
class FakeCamera extends MethodChannelMobileScanner {
  FakeCamera._();

  factory FakeCamera.install() {
    final camera = FakeCamera._();
    final previous = MobileScannerPlatform.instance;
    MobileScannerPlatform.instance = camera;
    MobileScannerController.resetPlatformSessionOwner();
    addTearDown(() {
      MobileScannerPlatform.instance = previous;
      unawaited(camera._captures.close());
      unawaited(camera._orientations.close());
    });
    return camera;
  }

  final _captures = StreamController<BarcodeCapture?>.broadcast();
  final _orientations = StreamController<DeviceOrientation>.broadcast();
  MobileScannerErrorCode? startError;

  /// Keeps a start waiting, like the permission dialog of the system.
  Completer<void>? startGate;
  var startCount = 0;
  var isOn = false;

  void showCode(String code) =>
      _captures.add(BarcodeCapture(barcodes: [Barcode(rawValue: code)]));

  void rotate() => _orientations.add(DeviceOrientation.landscapeLeft);

  @override
  Stream<DeviceOrientation> get deviceOrientationChangedStream =>
      _orientations.stream;

  @override
  Stream<BarcodeCapture?> get barcodesStream => _captures.stream;

  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();

  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();

  @override
  Future<MobileScannerViewAttributes> start(StartOptions startOptions) async {
    startCount++;
    await startGate?.future;
    if (startError case final errorCode?) {
      throw MobileScannerException(errorCode: errorCode);
    }
    isOn = true;
    return const MobileScannerViewAttributes(
      cameraDirection: CameraFacing.back,
      currentTorchMode: TorchState.unavailable,
      size: Size(100, 100),
    );
  }

  @override
  Future<void> stop({bool force = false}) async => isOn = false;

  @override
  Future<void> dispose() async => isOn = false;

  @override
  Widget buildCameraView() => const SizedBox();
}
