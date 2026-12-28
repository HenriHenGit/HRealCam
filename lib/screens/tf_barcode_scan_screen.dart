import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../models/tf_product_item.dart';
import '../models/watermark_config.dart';
import '../services/location_service.dart';
import '../services/orientation_service.dart';
import '../services/watermark_service.dart';
import '../theme/app_theme.dart';
import '../widgets/generated_barcode_view.dart';
import '../widgets/tf_quantity_sheet.dart';
import '../widgets/watermark_overlay.dart';
import 'tf_photo_capture_screen.dart';

/// Scanner for "TF Sản phẩm" mode:
/// - Detects barcode and captures the camera frame simultaneously (`returnImage: true`).
/// - Immediately prompts for TF quantity (slider default 1 + direct number input).
/// - Burns real-time camera watermark + `"X<qty>"` (font 30, warm yellow-white with shadow)
///   onto the captured photo and displays the rendered preview.
class TfBarcodeScanScreen extends StatefulWidget {
  const TfBarcodeScanScreen({super.key});

  @override
  State<TfBarcodeScanScreen> createState() => _TfBarcodeScanScreenState();
}

class _TfBarcodeScanScreenState extends State<TfBarcodeScanScreen> {
  final MobileScannerController _scannerController = MobileScannerController(
    detectionSpeed: DetectionSpeed.unrestricted,
    facing: CameraFacing.back,
    cameraResolution: const Size(1920, 1080),
    returnImage: true,
  );

  final WatermarkConfig _watermarkConfig = const WatermarkConfig();

  final ValueNotifier<List<TfProductItem>> _scannedItems =
      ValueNotifier<List<TfProductItem>>([]);
  final ValueNotifier<bool> _justScannedFlash = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _torchOn = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _autoCapture = ValueNotifier<bool>(true);
  final ValueNotifier<double> _zoomFactor = ValueNotifier<double>(0.0);
  final ValueNotifier<String?> _aimedCode = ValueNotifier<String?>(null);
  final ValueNotifier<bool> _isSaving = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _loadingGps = ValueNotifier<bool>(false);
  final ValueNotifier<DateTime> _now = ValueNotifier<DateTime>(DateTime.now());
  final ValueNotifier<DeviceOrientation> _deviceOrientation =
      ValueNotifier<DeviceOrientation>(DeviceOrientation.portraitUp);

  String _autoAddress = '';
  String _autoArea = '';
  String _autoCity = '';
  Uint8List? _lastAimedImage;

  String? _stableCandidate;
  int _stableCount = 0;
  DateTime? _globalPauseUntil;
  Timer? _aimClearTimer;
  Timer? _clockTimer;
  StreamSubscription<DeviceOrientation>? _orientationSub;
  bool _isPrompting = false;
  bool _popping = false;

  @override
  void initState() {
    super.initState();
    _orientationSub = OrientationService.orientationStream.listen((orient) {
      if (mounted && orient != _deviceOrientation.value) {
        _deviceOrientation.value = orient;
      }
    });
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        _now.value = DateTime.now();
      }
    });
    unawaited(_refreshLocation());
  }

  @override
  void dispose() {
    _aimClearTimer?.cancel();
    _clockTimer?.cancel();
    _orientationSub?.cancel();
    _scannerController.dispose();
    _scannedItems.dispose();
    _justScannedFlash.dispose();
    _torchOn.dispose();
    _autoCapture.dispose();
    _zoomFactor.dispose();
    _aimedCode.dispose();
    _isSaving.dispose();
    _loadingGps.dispose();
    _now.dispose();
    _deviceOrientation.dispose();
    super.dispose();
  }

  Future<void> _refreshLocation() async {
    if (_loadingGps.value) return;
    _loadingGps.value = true;
    final res = await LocationService.getCurrentLocation();
    if (!mounted) return;
    _autoAddress = res.streetAddress;
    _autoArea = res.area;
    _autoCity = res.shortCity;
    _loadingGps.value = false;
    // Trigger watermark overlay rebuild
    _now.value = DateTime.now();
  }

  List<String> _currentWatermarkLines(DateTime time) {
    return _watermarkConfig.buildLines(
      now: time,
      autoAddress: _autoAddress,
      autoArea: _autoArea,
      autoCity: _autoCity,
    );
  }

  double? _centerDistanceIfInBox(Barcode barcode, Size imageSize) {
    if (barcode.corners.isEmpty || imageSize.isEmpty) return null;

    double sumX = 0;
    double sumY = 0;
    for (final pt in barcode.corners) {
      sumX += pt.dx;
      sumY += pt.dy;
    }
    final normX = (sumX / barcode.corners.length) / imageSize.width;
    final normY = (sumY / barcode.corners.length) / imageSize.height;

    final bool isSensorLandscape = imageSize.width > imageSize.height;
    final double screenY = isSensorLandscape ? normX : normY;
    final double screenX = isSensorLandscape ? normY : normX;

    if (screenY < 0.39 || screenY > 0.61 || screenX < 0.08 || screenX > 0.92) {
      return null;
    }
    return (screenY - 0.5).abs();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_popping || _isPrompting || _isSaving.value || !mounted) return;

    String? bestRaw;
    double bestDist = double.infinity;

    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue?.trim();
      if (raw == null || raw.isEmpty) continue;

      final dist = _centerDistanceIfInBox(barcode, capture.size);
      if (dist != null && dist < bestDist) {
        bestDist = dist;
        bestRaw = raw;
      }
    }

    if (bestRaw == null) {
      _stableCandidate = null;
      _stableCount = 0;
      return;
    }

    if (_stableCandidate == bestRaw) {
      _stableCount++;
    } else {
      _stableCandidate = bestRaw;
      _stableCount = 1;
    }

    if (_stableCount < 3) return;

    if (capture.image != null) {
      _lastAimedImage = capture.image;
    }
    _aimedCode.value = bestRaw;
    _aimClearTimer?.cancel();
    _aimClearTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) _aimedCode.value = null;
    });

    if (!_autoCapture.value) return;

    final now = DateTime.now();
    if (_globalPauseUntil != null && now.isBefore(_globalPauseUntil!)) {
      return;
    }

    final frameBytes = capture.image ?? _lastAimedImage;
    if (frameBytes == null) return;

    unawaited(_captureAndPromptTf(bestRaw, frameBytes));
  }

  Future<void> _captureAndPromptTf(String code, Uint8List imageBytes) async {
    if (_isPrompting || _popping || !mounted) return;
    _isPrompting = true;
    _stableCandidate = null;
    _stableCount = 0;

    HapticFeedback.mediumImpact();
    _justScannedFlash.value = true;
    Future.delayed(const Duration(milliseconds: 350), () {
      if (mounted) _justScannedFlash.value = false;
    });

    final capturedAt = DateTime.now();
    final capturedOrientation = _deviceOrientation.value;
    final watermarkLines = _currentWatermarkLines(capturedAt);

    try {
      final result = await showTfQuantitySheet(
        context,
        initialBarcode: code,
        initialQuantity: 1,
        allowEditBarcode: false,
        capturedImageBytes: imageBytes,
        title: 'Nhập số lượng hàng TF',
        confirmLabel: 'Lưu ảnh TF',
      );

      if (!mounted) return;

      if (result == null) {
        _globalPauseUntil =
            DateTime.now().add(const Duration(milliseconds: 1400));
        return;
      }

      _isSaving.value = true;
      final itemId =
          '${capturedAt.millisecondsSinceEpoch}_${_scannedItems.value.length + 1}';

      final rawPath = await WatermarkService.saveRawTfPhoto(
        imageBytes: imageBytes,
        itemId: itemId,
      );

      final watermarkedPath = await WatermarkService.applyTfWatermarkAndSave(
        imageBytes: imageBytes,
        config: _watermarkConfig,
        lines: watermarkLines,
        quantity: result.quantity,
        itemId: itemId,
        deviceOrientation: capturedOrientation,
        saveToGallery: true,
      );

      final item = TfProductItem(
        id: itemId,
        barcode: result.barcode,
        quantity: result.quantity,
        rawPhotoPath: rawPath,
        watermarkedPhotoPath: watermarkedPath,
        watermarkLines: watermarkLines,
        scannedAt: capturedAt,
        orientationIndex: capturedOrientation.index,
      );

      if (!mounted) return;
      _scannedItems.value = [..._scannedItems.value, item];
      _isSaving.value = false;

      // Immediately show the rendered photo (real-time corner + X<qty> size 30)
      final finishNow = await _showCapturedPreviewDialog(item);
      if (!mounted) return;
      if (finishNow == true) {
        _finishScanning();
        return;
      }

      _globalPauseUntil =
          DateTime.now().add(const Duration(milliseconds: 1200));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi lưu ảnh TF: $e')),
        );
      }
    } finally {
      if (mounted) {
        _isSaving.value = false;
      }
      _isPrompting = false;
    }
  }

  Future<bool?> _showCapturedPreviewDialog(TfProductItem item) {
    final photoPath = item.displayPhotoPath;
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFF0E1824),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    color: Colors.greenAccent,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Ảnh TF đã gắn thông tin',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.gs25Blue.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'X${item.quantity}',
                      style: const TextStyle(
                        color: Color(0xFFFFF5B8),
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (photoPath != null && File(photoPath).existsSync())
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.48,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: InteractiveViewer(
                      minScale: 1.0,
                      maxScale: 3.5,
                      child: Image.file(
                        File(photoPath),
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              GeneratedBarcodeView(
                data: item.barcode,
                height: 44,
                showText: true,
                textFontSize: 12,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white30),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                      label: const Text('Quét tiếp'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.gs25Blue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.list_alt_rounded, size: 18),
                      label: Text(
                        'Danh sách (${_scannedItems.value.length})',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _removeItem(int index) async {
    final next = List<TfProductItem>.from(_scannedItems.value);
    final removed = next.removeAt(index);
    _scannedItems.value = next;
    await WatermarkService.deleteTfPhotoFiles(
      rawPhotoPath: removed.rawPhotoPath,
      watermarkedPhotoPath: removed.watermarkedPhotoPath,
    );
  }

  void _finishScanning() {
    if (_popping) return;
    _popping = true;
    Navigator.of(context).pop(List<TfProductItem>.from(_scannedItems.value));
  }

  Future<void> _openNoBarcodeCapture() async {
    if (_isPrompting || _isSaving.value || _popping) return;
    _isPrompting = true;
    try {
      await _scannerController.stop();
      if (!mounted) return;
      final extraItems = await Navigator.of(context).push<List<TfProductItem>>(
        MaterialPageRoute(builder: (_) => const TfPhotoCaptureScreen()),
      );
      if (!mounted) return;
      if (extraItems != null && extraItems.isNotEmpty) {
        _scannedItems.value = [..._scannedItems.value, ...extraItems];
      }
    } finally {
      if (mounted && !_popping) {
        try {
          await _scannerController.start();
        } catch (_) {}
      }
      _isPrompting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _finishScanning();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _finishScanning,
          ),
          title: const Text('Quét TF Sản phẩm'),
          actions: [
            TextButton.icon(
              onPressed: _openNoBarcodeCapture,
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFFFF5B8),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.camera_alt_rounded, size: 17),
              label: const Text(
                'Không mã',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: _loadingGps,
              builder: (_, loading, _) => IconButton(
                tooltip: 'Cập nhật GPS',
                onPressed: loading ? null : _refreshLocation,
                icon: loading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.gs25SkyBlue,
                        ),
                      )
                    : Icon(
                        Icons.my_location_rounded,
                        color: _autoAddress.isNotEmpty
                            ? Colors.greenAccent
                            : Colors.white70,
                      ),
              ),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: _torchOn,
              builder: (_, isOn, _) => IconButton(
                tooltip: 'Bật/Tắt đèn pin',
                onPressed: () async {
                  await _scannerController.toggleTorch();
                  _torchOn.value = !isOn;
                },
                icon: Icon(
                  isOn ? Icons.flash_on : Icons.flash_off,
                  color: isOn ? AppTheme.gs25SkyBlue : Colors.white,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Đổi camera',
              onPressed: () => _scannerController.switchCamera(),
              icon: const Icon(Icons.cameraswitch_rounded),
            ),
          ],
        ),
        body: Column(
          children: [
            // Mode bar
            Container(
              height: 46,
              color: const Color(0xFF101C2C),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: ValueListenableBuilder<bool>(
                valueListenable: _autoCapture,
                builder: (_, isAuto, _) => Row(
                  children: [
                    Icon(
                      isAuto ? Icons.center_focus_strong : Icons.touch_app,
                      size: 18,
                      color: const Color(0xFFFFF5B8),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isAuto
                            ? 'Tự động quét + chụp ảnh TF khi đúng khung'
                            : 'Chế độ thủ công (ngắm rồi bấm Chụp & Nhập TF)',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    Switch.adaptive(
                      value: isAuto,
                      onChanged: (v) => _autoCapture.value = v,
                    ),
                  ],
                ),
              ),
            ),

            // Live scanner area
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MobileScanner(
                    controller: _scannerController,
                    onDetect: _onDetect,
                  ),

                  // Target frame overlay
                  IgnorePointer(
                    child: ValueListenableBuilder<bool>(
                      valueListenable: _justScannedFlash,
                      builder: (_, flash, _) => LayoutBuilder(
                        builder: (_, constraints) {
                          final boxW = (constraints.maxWidth * 0.84)
                              .clamp(240.0, 340.0);
                          final boxH = (constraints.maxHeight * 0.22)
                              .clamp(96.0, 130.0);
                          final rect = Rect.fromCenter(
                            center: Offset(
                              constraints.maxWidth / 2,
                              constraints.maxHeight / 2,
                            ),
                            width: boxW,
                            height: boxH,
                          );
                          return CustomPaint(
                            painter: _TfScanMaskPainter(
                              scanRect: rect,
                              borderColor: flash
                                  ? Colors.greenAccent
                                  : const Color(0xFFFFF5B8),
                            ),
                          );
                        },
                      ),
                    ),
                  ),

                  // Live real-time watermark preview in the bottom-right corner
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    bottom: 84,
                    child: IgnorePointer(
                      child: ValueListenableBuilder<DateTime>(
                        valueListenable: _now,
                        builder: (_, now, _) =>
                            ValueListenableBuilder<DeviceOrientation>(
                          valueListenable: _deviceOrientation,
                          builder: (_, orient, _) => WatermarkOverlay(
                            config: _watermarkConfig,
                            lines: _currentWatermarkLines(now),
                            deviceOrientation: orient,
                            onTap: () {},
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Aimed barcode pill / manual capture button
                  Positioned(
                    bottom: 52,
                    left: 16,
                    right: 16,
                    child: ValueListenableBuilder<String?>(
                      valueListenable: _aimedCode,
                      builder: (_, aimed, _) => ValueListenableBuilder<bool>(
                        valueListenable: _autoCapture,
                        builder: (_, isAuto, _) {
                          if (aimed == null) {
                            return const Text(
                              'Đưa mã vạch sản phẩm vào khung để quét & chụp ảnh TF',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                shadows: [
                                  Shadow(color: Colors.black, blurRadius: 6),
                                ],
                              ),
                            );
                          }
                          return Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.78),
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                  color: const Color(0xFFFFF5B8)
                                      .withValues(alpha: 0.8),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    aimed,
                                    style: const TextStyle(
                                      fontFamily: 'RobotoMono',
                                      color: Color(0xFFFFF5B8),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  if (!isAuto) ...[
                                    const SizedBox(width: 10),
                                    FilledButton.tonal(
                                      onPressed: () {
                                        final bytes = _lastAimedImage;
                                        if (bytes != null) {
                                          unawaited(
                                            _captureAndPromptTf(aimed, bytes),
                                          );
                                        }
                                      },
                                      style: FilledButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                      ),
                                      child: const Text('+ Chụp & Nhập TF'),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),

                  // Zoom slider
                  Positioned(
                    bottom: 6,
                    left: 16,
                    right: 16,
                    child: ValueListenableBuilder<double>(
                      valueListenable: _zoomFactor,
                      builder: (_, zoom, _) => Row(
                        children: [
                          const Icon(
                            Icons.zoom_out,
                            size: 18,
                            color: Colors.white70,
                          ),
                          Expanded(
                            child: Slider(
                              value: zoom,
                              min: 0.0,
                              max: 0.8,
                              onChanged: (v) async {
                                _zoomFactor.value = v;
                                try {
                                  await _scannerController.setZoomScale(v);
                                } catch (_) {}
                              },
                            ),
                          ),
                          const Icon(
                            Icons.zoom_in,
                            size: 18,
                            color: Colors.white70,
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Saving overlay
                  ValueListenableBuilder<bool>(
                    valueListenable: _isSaving,
                    builder: (_, saving, _) {
                      if (!saving) return const SizedBox.shrink();
                      return Container(
                        color: Colors.black.withValues(alpha: 0.65),
                        alignment: Alignment.center,
                        child: const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(
                              color: Color(0xFFFFF5B8),
                            ),
                            SizedBox(height: 12),
                            Text(
                              'Đang gắn Real-time & số lượng TF lên ảnh...',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),

            // Fixed-height bottom tray
            Container(
              height: 126,
              color: const Color(0xFF101C2C),
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
              child: ValueListenableBuilder<List<TfProductItem>>(
                valueListenable: _scannedItems,
                builder: (_, items, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 42,
                      child: items.isEmpty
                          ? const Center(
                              child: Text(
                                'Sản phẩm TF đã quét sẽ hiển thị tại đây...',
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 12.5,
                                ),
                              ),
                            )
                          : ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: items.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 8),
                              itemBuilder: (_, index) {
                                final revIndex = items.length - 1 - index;
                                final item = items[revIndex];
                                return InputChip(
                                  avatar: CircleAvatar(
                                    backgroundColor: AppTheme.gs25Blue,
                                    child: Text(
                                      'X${item.quantity}',
                                      style: const TextStyle(
                                        color: Color(0xFFFFF5B8),
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  label: Text(
                                    item.hasBarcode
                                        ? item.barcode
                                        : 'Không mã #${revIndex + 1}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => BarcodeReviewScreen(
                                          barcode: item.barcode,
                                          quantity: item.quantity,
                                          photoPath: item.displayPhotoPath,
                                          initialShowPhoto: true,
                                        ),
                                      ),
                                    );
                                  },
                                  onDeleted: () => _removeItem(revIndex),
                                );
                              },
                            ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: items.isEmpty ? null : _finishScanning,
                        icon: const Icon(Icons.check_circle_outline_rounded),
                        label: Text(
                          items.isEmpty
                              ? 'Chưa quét sản phẩm TF nào'
                              : 'Lưu & Xem danh sách (${items.length} SP)',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TfScanMaskPainter extends CustomPainter {
  final Rect scanRect;
  final Color borderColor;

  const _TfScanMaskPainter({
    required this.scanRect,
    required this.borderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final fullRect = Rect.fromLTWH(0, 0, size.width, size.height);
    final cutout = RRect.fromRectAndRadius(scanRect, const Radius.circular(12));

    final path = Path()
      ..addRect(fullRect)
      ..addRRect(cutout)
      ..fillType = PathFillType.evenOdd;

    canvas.drawPath(
      path,
      Paint()..color = Colors.black.withValues(alpha: 0.45),
    );

    canvas.drawRRect(
      cutout,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    final midY = scanRect.center.dy;
    canvas.drawLine(
      Offset(scanRect.left + 16, midY),
      Offset(scanRect.right - 16, midY),
      Paint()
        ..color = borderColor == Colors.greenAccent
            ? Colors.greenAccent
            : Colors.redAccent.withValues(alpha: 0.85)
        ..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(covariant _TfScanMaskPainter oldDelegate) =>
      oldDelegate.scanRect != scanRect ||
      oldDelegate.borderColor != borderColor;
}
