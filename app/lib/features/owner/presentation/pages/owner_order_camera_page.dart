import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'package:kantin_cerdas/shared/widgets/kc_empty_state.dart';
import 'package:kantin_cerdas/shared/widgets/kc_loading_state.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// Camera route for UI-OWNER-007. Returns one decoded string to the lookup page.
class OwnerOrderCameraPage extends StatefulWidget {
  const OwnerOrderCameraPage({super.key});

  @override
  State<OwnerOrderCameraPage> createState() => _OwnerOrderCameraPageState();
}

class _OwnerOrderCameraPageState extends State<OwnerOrderCameraPage>
    with WidgetsBindingObserver {
  static const _cameraTimeout = Duration(seconds: 20);
  static const _scanTimeout = Duration(seconds: 45);
  static const _cameraUnavailable =
      'Kamera belum dapat digunakan. Coba lagi atau masukkan nomor pesanan.';

  MobileScannerController? _camera;
  MobileScannerController? _transitionCamera;
  Timer? _transitionDeadline;
  Timer? _scanDeadline;
  String? _failure;
  bool _invalidBarcode = false;
  bool _foreground = true;
  bool _finished = false;
  bool _routeIsCurrent = false;

  bool get _shouldRun =>
      mounted &&
      !_finished &&
      _foreground &&
      ModalRoute.of(context)?.isCurrent == true;

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _prepareCamera();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.isCurrentOf(context) == true;
    if (_routeIsCurrent == current) return;
    _routeIsCurrent = current;
    if (!current) _cancelScanDeadline();
    _scheduleCameraSync();
  }

  void _prepareCamera() {
    _camera = MobileScannerController(
      autoStart: false,
      formats: const [BarcodeFormat.code128],
    );
  }

  void _scheduleCameraSync() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_syncCamera());
    });
  }

  void _retry() {
    if (_camera != null || !_shouldRun) return;
    setState(() {
      _failure = null;
      _invalidBarcode = false;
      _prepareCamera();
    });
    _scheduleCameraSync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) _cancelScanDeadline();
    unawaited(_syncCamera());
  }

  Future<void> _syncCamera() async {
    final camera = _camera;
    if (camera == null || _transitionCamera != null || _finished || !mounted) {
      return;
    }

    final shouldRun = _shouldRun;
    if (shouldRun == camera.value.isRunning) {
      if (shouldRun) _startScanDeadline();
      return;
    }

    _transitionCamera = camera;
    _transitionDeadline = Timer(
      _cameraTimeout,
      () => _fail(camera, 'Kamera terlalu lama merespons.'),
    );
    try {
      if (shouldRun) {
        await camera.start();
        if (!mounted || _camera != camera) return;
        final error = camera.value.error;
        if (error != null) {
          _fail(camera, _cameraMessage(error));
        } else if (!camera.value.isRunning) {
          _fail(camera, _cameraUnavailable);
        }
      } else {
        await camera.stop();
      }
    } on MobileScannerException catch (error) {
      _fail(camera, _cameraMessage(error));
    } catch (_) {
      _fail(camera, _cameraUnavailable);
    } finally {
      if (_transitionCamera == camera) {
        _clearCameraTransition();
        if (mounted && _camera == camera && !_finished) {
          if (_shouldRun != camera.value.isRunning) {
            // The app may enter the background while the permission prompt or
            // native camera transition is still in progress.
            unawaited(_syncCamera());
          } else if (_shouldRun) {
            _startScanDeadline();
          }
        }
      }
    }
  }

  String _cameraMessage(
    MobileScannerException error,
  ) => switch (error.errorCode) {
    MobileScannerErrorCode.permissionDenied =>
      'Izin kamera belum diberikan. Izinkan kamera di pengaturan perangkat atau masukkan nomor pesanan.',
    MobileScannerErrorCode.unsupported =>
      'Perangkat ini tidak menyediakan kamera untuk memindai.',
    _ => _cameraUnavailable,
  };

  void _startScanDeadline() {
    final camera = _camera;
    if (camera == null || _scanDeadline != null) return;
    _scanDeadline = Timer(
      _scanTimeout,
      () => _fail(camera, 'Barcode belum terbaca. Coba pindai lagi.'),
    );
  }

  void _cancelScanDeadline() {
    _scanDeadline?.cancel();
    _scanDeadline = null;
  }

  void _fail(MobileScannerController camera, String message) {
    if (!mounted || _finished || _camera != camera) return;
    setState(() {
      _failure = message;
      _releaseCamera();
    });
  }

  void _handleDetection(
    MobileScannerController camera,
    BarcodeCapture capture,
  ) {
    if (!_shouldRun || _camera != camera || !camera.value.isRunning) return;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (barcode.format == BarcodeFormat.code128 &&
          value != null &&
          value.trim().isNotEmpty) {
        _close(value);
        return;
      }
    }
    if (!_invalidBarcode) {
      setState(() => _invalidBarcode = true);
    }
  }

  void _close([String? value]) {
    if (!mounted || _finished || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    // Set synchronously before popping so another frame cannot submit again.
    _finished = true;
    _releaseCamera();
    Navigator.of(context).pop(value);
  }

  void _clearCameraTransition() {
    _transitionDeadline?.cancel();
    _transitionDeadline = null;
    _transitionCamera = null;
  }

  void _releaseCamera() {
    _cancelScanDeadline();
    _clearCameraTransition();
    final camera = _camera;
    _camera = null;
    if (camera != null) {
      unawaited(camera.dispose().catchError((Object _) {}));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _finished = true;
    _releaseCamera();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    final theme = Theme.of(context);

    return PopScope<String>(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _finished = true;
          _releaseCamera();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Pindai Pesanan')),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(KcSpacing.pageHorizontal),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (camera != null) ...[
                  Text(
                    'Arahkan kamera ke barcode Code 128 pada layar Customer.',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: KcSpacing.md),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(KcRadius.card),
                    child: AspectRatio(
                      aspectRatio: 4 / 3,
                      child: MobileScanner(
                        key: ObjectKey(camera),
                        controller: camera,
                        onDetect: (capture) =>
                            _handleDetection(camera, capture),
                        onDetectError: (_, _) =>
                            _fail(camera, _cameraUnavailable),
                        placeholderBuilder: (_) => const KcLoadingState(
                          message: 'Menyiapkan kamera...',
                        ),
                        errorBuilder: (_, error) =>
                            Center(child: Text(_cameraMessage(error))),
                        overlayBuilder: (_, constraints) => IgnorePointer(
                          child: Center(
                            child: SizedBox(
                              width: constraints.maxWidth * 0.8,
                              height: constraints.maxHeight * 0.25,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: theme.colorScheme.primary,
                                    width: 2,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    KcRadius.control,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_invalidBarcode) ...[
                    const SizedBox(height: KcSpacing.sm),
                    Semantics(
                      liveRegion: true,
                      child: const Text(
                        'Barcode tidak valid. Arahkan kamera dan pindai lagi.',
                      ),
                    ),
                  ],
                ] else if (_failure case final message?)
                  KcEmptyState(
                    icon: Icons.videocam_off_outlined,
                    title: 'Pemindaian belum berhasil',
                    description: message,
                    actionLabel: 'Coba Pindai Lagi',
                    onAction: _retry,
                  ),
                const SizedBox(height: KcSpacing.md),
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: KcSizes.minimumTouchTarget,
                  ),
                  child: OutlinedButton(
                    onPressed: _close,
                    child: const Text('Masukkan Nomor Manual'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
