import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Whether this device can scan, and a camera session to do it with. Tests
/// replace it with a fake through [codeScannerProvider].
abstract class CodeScanner {
  /// False where there is only typing (Windows, Linux).
  bool get isSupported;

  CodeScannerSession open();
}

enum CodeScannerStatus { starting, ready, denied, unavailable }

/// One screen's use of the camera. It starts when [buildPreview] is shown
/// (which may ask for permission) and stops with [dispose].
abstract class CodeScannerSession {
  ValueListenable<CodeScannerStatus> get status;

  /// Null when this camera has no torch.
  ValueListenable<bool?> get torchOn;

  /// The text of every QR code seen, repeated while it stays in view.
  Stream<String> get codes;

  Widget buildPreview();

  /// Starts again after [stop] or [freeze], or once permission was given.
  Future<void> start();

  Future<void> stop();

  /// Holds the last picture on screen while a code is being checked.
  Future<void> freeze();

  Future<void> toggleTorch();

  void dispose();
}

final Provider<CodeScanner> codeScannerProvider =
    Provider<CodeScanner>((ref) => const MobileCodeScanner());

/// [CodeScanner] on mobile_scanner: phones and tablets only. Codes are read
/// on the device; no picture is kept or sent.
class MobileCodeScanner implements CodeScanner {
  const MobileCodeScanner();

  @override
  bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  CodeScannerSession open() => _MobileScannerSession();
}

class _MobileScannerSession implements CodeScannerSession {
  _MobileScannerSession() {
    _controller.addListener(_read);
  }

  final MobileScannerController _controller =
      MobileScannerController(formats: const <BarcodeFormat>[BarcodeFormat.qrCode]);
  final ValueNotifier<CodeScannerStatus> _status =
      ValueNotifier<CodeScannerStatus>(CodeScannerStatus.starting);
  final ValueNotifier<bool?> _torch = ValueNotifier<bool?>(null);

  void _read() {
    final MobileScannerState s = _controller.value;
    _status.value = switch (s.error?.errorCode) {
      MobileScannerErrorCode.permissionDenied => CodeScannerStatus.denied,
      null => s.isInitialized ? CodeScannerStatus.ready : CodeScannerStatus.starting,
      _ => CodeScannerStatus.unavailable,
    };
    _torch.value = switch (s.torchState) {
      TorchState.unavailable => null,
      TorchState.on => true,
      TorchState.off || TorchState.auto => false,
    };
  }

  @override
  ValueListenable<CodeScannerStatus> get status => _status;

  @override
  ValueListenable<bool?> get torchOn => _torch;

  @override
  Stream<String> get codes => _controller.barcodes
      // A frame the camera couldn't read is followed by another one.
      .handleError((Object _) {})
      .expand((BarcodeCapture c) => c.barcodes)
      .map((Barcode b) => b.rawValue)
      .where((String? text) => text != null)
      .cast<String>();

  @override
  Widget buildPreview() => MobileScanner(
        controller: _controller,
        errorBuilder: (_, _) => const SizedBox.expand(),
        placeholderBuilder: (_) => const SizedBox.expand(),
      );

  @override
  Future<void> start() async {
    try {
      await _controller.start();
    } on MobileScannerException {
      // Already starting, or closed meanwhile: [status] has the outcome.
    }
  }

  @override
  Future<void> stop() => _controller.stop();

  @override
  Future<void> freeze() => _controller.pause();

  @override
  Future<void> toggleTorch() async {
    try {
      await _controller.toggleTorch();
    } on MobileScannerException {
      // The camera stopped at the same moment; the torch is off with it.
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_read);
    unawaited(_controller.dispose());
    _status.dispose();
    _torch.dispose();
  }
}
