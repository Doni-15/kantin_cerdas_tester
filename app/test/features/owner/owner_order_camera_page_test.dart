import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'package:kantin_cerdas/features/owner/presentation/pages/owner_order_camera_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_order_scan_page.dart';

class _TestCamera extends MobileScannerPlatform {
  final captures = StreamController<BarcodeCapture?>.broadcast();
  final starts = <StartOptions>[];
  Completer<MobileScannerViewAttributes>? startupGate;
  MobileScannerException? startupError;
  int stops = 0;
  int disposals = 0;

  static const view = MobileScannerViewAttributes(
    cameraDirection: CameraFacing.back,
    currentTorchMode: TorchState.off,
    size: Size(640, 480),
  );

  @override
  Stream<BarcodeCapture?> get barcodesStream => captures.stream;

  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();

  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();

  @override
  Widget buildCameraView() => const SizedBox.expand();

  @override
  Future<MobileScannerViewAttributes> start(StartOptions options) async {
    starts.add(options);
    if (startupError case final error?) throw error;
    return startupGate?.future ?? view;
  }

  @override
  Future<void> stop() async {
    stops++;
  }

  @override
  Future<void> dispose() async {
    disposals++;
  }

  void capture(String? value, {BarcodeFormat format = BarcodeFormat.code128}) {
    captures.add(
      BarcodeCapture(
        barcodes: [Barcode(rawValue: value, format: format)],
      ),
    );
  }
}

Future<void> _openScanner(
  WidgetTester tester, {
  required List<String> lookups,
  bool waitForPreview = true,
}) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => OwnerOrderScanPage(
          onLookupCode: lookups.add,
          onOpenOrderDetail: (_) {},
          onTriggerCameraScan: () => Navigator.of(context).push<String>(
            MaterialPageRoute(builder: (_) => const OwnerOrderCameraPage()),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Buka Pemindai Code 128'));
  if (waitForPreview) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
}

void main() {
  final realPlatform = MobileScannerPlatform.instance;
  late _TestCamera camera;

  setUp(() {
    camera = _TestCamera();
    MobileScannerPlatform.instance = camera;
    MobileScannerController.resetPlatformSessionOwner();
  });

  tearDown(() async {
    await camera.captures.close();
    MobileScannerController.resetPlatformSessionOwner();
    MobileScannerPlatform.instance = realPlatform;
  });

  testWidgets('Code 128 asli dengan nol awal dikirim ke lookup sekali', (
    tester,
  ) async {
    final lookups = <String>[];
    await _openScanner(tester, lookups: lookups);
    expect(camera.starts.single.formats, [BarcodeFormat.code128]);

    camera.capture('kode-qr', format: BarcodeFormat.qrCode);
    camera.capture(null);
    await tester.pumpAndSettle();
    expect(lookups, isEmpty);
    expect(find.textContaining('Barcode tidak valid'), findsOneWidget);

    camera.capture('00042');
    camera.capture('00043');
    await tester.pumpAndSettle();
    expect(lookups, ['00042']);
    expect(find.text('00042'), findsOneWidget);
    expect(find.byType(OwnerOrderCameraPage), findsNothing);
    expect(camera.disposals, 1);
  });

  testWidgets(
    'izin ditolak menampilkan fallback dan input manual tetap bekerja',
    (tester) async {
      camera.startupError = const MobileScannerException(
        errorCode: MobileScannerErrorCode.permissionDenied,
      );
      final lookups = <String>[];
      await _openScanner(tester, lookups: lookups);

      expect(
        find.textContaining('Izin kamera belum diberikan'),
        findsOneWidget,
      );
      await tester.tap(find.text('Masukkan Nomor Manual'));
      await tester.pumpAndSettle();
      expect(lookups, isEmpty);

      await tester.enterText(find.byType(TextFormField), '00007');
      await tester.ensureVisible(find.text('Cari Pesanan'));
      await tester.tap(find.text('Cari Pesanan'));
      await tester.pumpAndSettle();
      expect(lookups, ['00007']);
    },
  );

  testWidgets(
    'jeda aplikasi menghentikan kamera dan resume mengaktifkannya kembali',
    (tester) async {
      final lookups = <String>[];
      await _openScanner(tester, lookups: lookups);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(camera.stops, 1);

      camera.capture('00001');
      await tester.pump();
      expect(lookups, isEmpty);
      expect(find.byType(OwnerOrderCameraPage), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(camera.starts, hasLength(2));
      camera.capture('00002');
      await tester.pumpAndSettle();
      expect(lookups, ['00002']);
    },
  );

  testWidgets(
    'rute yang menutupi kamera menghentikan pembacaan sampai kembali',
    (tester) async {
      final lookups = <String>[];
      await _openScanner(tester, lookups: lookups);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        navigator.push<void>(
          MaterialPageRoute(
            builder: (_) => const Scaffold(body: Text('Rute lain')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(camera.stops, 1);
      camera.capture('00052');
      await tester.pumpAndSettle();
      expect(lookups, isEmpty);
      expect(find.text('Rute lain'), findsOneWidget);

      navigator.pop();
      await tester.pumpAndSettle();
      expect(camera.starts, hasLength(2));
      camera.capture('00053');
      await tester.pumpAndSettle();
      expect(lookups, ['00053']);
    },
  );

  testWidgets(
    'tidak ada pembacaan hingga batas pindai dan kamera dapat dicoba ulang',
    (tester) async {
      final lookups = <String>[];
      await _openScanner(tester, lookups: lookups);
      await tester.pump(const Duration(seconds: 46));
      await tester.pumpAndSettle();
      expect(
        find.text('Barcode belum terbaca. Coba pindai lagi.'),
        findsOneWidget,
      );
      expect(camera.disposals, 1);
      expect(lookups, isEmpty);

      await tester.tap(find.text('Coba Pindai Lagi'));
      await tester.pumpAndSettle();
      expect(camera.starts, hasLength(2));
      camera.capture('00099');
      await tester.pumpAndSettle();
      expect(lookups, ['00099']);
    },
  );

  testWidgets(
    'keluar sebelum kamera siap membatalkan timer dan hasil startup',
    (tester) async {
      final startup = Completer<MobileScannerViewAttributes>();
      camera.startupGate = startup;
      final lookups = <String>[];
      await _openScanner(tester, lookups: lookups, waitForPreview: false);
      expect(camera.starts, hasLength(1));

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(OwnerOrderCameraPage), findsNothing);
      expect(camera.stops, 1);

      startup.complete(_TestCamera.view);
      camera.capture('00073');
      await tester.pumpAndSettle();
      expect(camera.disposals, 1);
      expect(camera.starts, hasLength(1));
      expect(lookups, isEmpty);
    },
  );

  testWidgets(
    'batas waktu pembukaan tetap memungkinkan manual dan mengabaikan hasil terlambat',
    (tester) async {
      final startup = Completer<MobileScannerViewAttributes>();
      camera.startupGate = startup;
      final lookups = <String>[];
      await _openScanner(tester, lookups: lookups, waitForPreview: false);
      expect(camera.starts, hasLength(1));

      await tester.pump(const Duration(seconds: 21));
      await tester.pumpAndSettle();
      expect(find.text('Kamera terlalu lama merespons.'), findsOneWidget);
      await tester.tap(find.text('Masukkan Nomor Manual'));
      await tester.pumpAndSettle();

      startup.complete(_TestCamera.view);
      camera.capture('00018');
      await tester.pumpAndSettle();
      expect(camera.disposals, 1);
      expect(find.byType(OwnerOrderScanPage), findsOneWidget);
      expect(lookups, isEmpty);
    },
  );
}
