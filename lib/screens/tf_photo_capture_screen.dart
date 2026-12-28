import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/tf_product_item.dart';
import '../models/watermark_config.dart';
import '../services/location_service.dart';
import '../services/orientation_service.dart';
import '../services/watermark_service.dart';
import '../theme/app_theme.dart';
import '../widgets/generated_barcode_view.dart';
import '../widgets/tf_quantity_sheet.dart';
import '../widgets/watermark_overlay.dart';

/// Camera capture screen for TF products that do NOT have a clear barcode:
/// takes a product photo directly, prompts for TF quantity (optional barcode),
/// burns `X<qty>` (bottom-left) + real-time info (bottom-right), and returns
/// all captured [TfProductItem]s.
class TfPhotoCaptureScreen extends StatefulWidget {
  const TfPhotoCaptureScreen({super.key});

  @override
  State<TfPhotoCaptureScreen> createState() => _TfPhotoCaptureScreenState();
}

class _TfPhotoCaptureScreenState extends State<TfPhotoCaptureScreen>
    with WidgetsBindingObserver {
  final WatermarkConfig _watermarkConfig = const WatermarkConfig();

  List<CameraDescription> _cameras = [];
  CameraController? _controller;
  int _selectedCameraIndex = 0;

  bool _isInitializing = true;
  bool _isCapturing = false;
  bool _showShutterFlash = false;
  String? _cameraError;

  FlashMode _flashMode = FlashMode.off;
  double _currentZoom = 1.0;
  double _minZoom = 1.0;
  double _maxZoom = 1.0;
  double _baseZoom = 1.0;

  DateTime _now = DateTime.now();
  Timer? _clockTimer;
  DeviceOrientation _deviceOrientation = DeviceOrientation.portraitUp;
  StreamSubscription<DeviceOrientation>? _orientationSub;

  String _autoAddress = '';
  String _autoArea = '';
  String _autoCity = '';
  bool _loadingGps = false;

  final List<TfProductItem> _capturedItems = [];
  bool _popping = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _orientationSub = OrientationService.orientationStream.listen((orient) {
      if (mounted && orient != _deviceOrientation) {
        setState(() => _deviceOrientation = orient);
      }
    });
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
    unawaited(_bootstrap());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _orientationSub?.cancel();
    _clockTimer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    if (state == AppLifecycleState.inactive) {
      controller.dispose();
      _controller = null;
    } else if (state == AppLifecycleState.resumed) {
      if (_cameras.isNotEmpty) {
        _initCamera(_cameras[_selectedCameraIndex]);
      }
    }
  }

  Future<void> _bootstrap() async {
    await _initPermissionsAndCameras();
    unawaited(_refreshLocation());
  }

  Future<void> _initPermissionsAndCameras() async {
    setState(() {
      _isInitializing = true;
      _cameraError = null;
    });

    final status = await Permission.camera.request();
    if (!status.isGranted) {
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _cameraError = 'Ứng dụng cần quyền Camera để chụp ảnh sản phẩm TF.';
        });
      }
      return;
    }

    try {
      _cameras = List<CameraDescription>.from(await availableCameras());
      if (_cameras.isEmpty) {
        if (mounted) {
          setState(() {
            _isInitializing = false;
            _cameraError = 'Không tìm thấy camera trên thiết bị.';
          });
        }
        return;
      }

      final backIdx = _cameras.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
      );
      _selectedCameraIndex = backIdx >= 0 ? backIdx : 0;
      await _initCamera(_cameras[_selectedCameraIndex]);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _cameraError = 'Lỗi khởi tạo camera: $e';
        });
      }
    }
  }

  Future<void> _initCamera(CameraDescription description) async {
    final prev = _controller;
    _controller = null;
    await prev?.dispose();

    final controller = CameraController(
      description,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    try {
      await controller.initialize();
      _minZoom = await controller.getMinZoomLevel();
      _maxZoom = await controller.getMaxZoomLevel();
      _currentZoom = 1.0.clamp(_minZoom, _maxZoom);
      try {
        await controller.setZoomLevel(_currentZoom);
      } catch (_) {}
      try {
        await controller.setFlashMode(_flashMode);
      } catch (_) {
        _flashMode = FlashMode.off;
      }

      if (mounted) {
        setState(() {
          _controller = controller;
          _isInitializing = false;
          _cameraError = null;
        });
      }
    } catch (e) {
      await controller.dispose();
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _cameraError = 'Không thể mở camera: $e';
        });
      }
    }
  }

  Future<void> _refreshLocation() async {
    if (_loadingGps) return;
    setState(() => _loadingGps = true);
    final res = await LocationService.getCurrentLocation();
    if (!mounted) return;
    setState(() {
      _loadingGps = false;
      if (res.streetAddress.isNotEmpty) _autoAddress = res.streetAddress;
      if (res.area.isNotEmpty) _autoArea = res.area;
      if (res.shortCity.isNotEmpty) _autoCity = res.shortCity;
    });
  }

  Future<void> _cycleFlash() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    final next = switch (_flashMode) {
      FlashMode.off => FlashMode.auto,
      FlashMode.auto => FlashMode.always,
      FlashMode.always => FlashMode.torch,
      FlashMode.torch => FlashMode.off,
    };

    try {
      await controller.setFlashMode(next);
      if (mounted) setState(() => _flashMode = next);
    } catch (_) {}
  }

  IconData _flashIcon() {
    return switch (_flashMode) {
      FlashMode.off => Icons.flash_off,
      FlashMode.auto => Icons.flash_auto,
      FlashMode.always => Icons.flash_on,
      FlashMode.torch => Icons.highlight,
    };
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _isCapturing) return;
    setState(() => _isInitializing = true);
    _selectedCameraIndex = (_selectedCameraIndex + 1) % _cameras.length;
    await _initCamera(_cameras[_selectedCameraIndex]);
  }

  List<String> _buildLines(DateTime time) {
    return _watermarkConfig.buildLines(
      now: time,
      autoAddress: _autoAddress,
      autoArea: _autoArea,
      autoCity: _autoCity,
    );
  }

  Future<void> _captureAndPrompt() async {
    final controller = _controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        _isCapturing) {
      return;
    }

    setState(() {
      _isCapturing = true;
      _showShutterFlash = true;
    });

    Future.delayed(const Duration(milliseconds: 120), () {
      if (mounted) setState(() => _showShutterFlash = false);
    });

    try {
      HapticFeedback.mediumImpact();
      final xFile = await controller.takePicture();
      final bytes = await xFile.readAsBytes();
      if (!mounted) return;

      final capturedAt = DateTime.now();
      final capturedOrientation = _deviceOrientation;
      final watermarkLines = _buildLines(capturedAt);

      final result = await showTfQuantitySheet(
        context,
        initialBarcode: '',
        initialQuantity: 1,
        allowEditBarcode: true,
        allowEmptyBarcode: true,
        capturedImageBytes: bytes,
        title: 'Nhập số lượng TF (không mã)',
        confirmLabel: 'Lưu ảnh TF',
      );

      if (result == null || !mounted) return;

      final itemId =
          '${capturedAt.millisecondsSinceEpoch}_${_capturedItems.length + 1}';

      final rawPath = await WatermarkService.saveRawTfPhoto(
        imageBytes: bytes,
        itemId: itemId,
      );

      final watermarkedPath = await WatermarkService.applyTfWatermarkAndSave(
        imageBytes: bytes,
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
      setState(() => _capturedItems.add(item));

      final finishNow = await _showCapturedPreviewDialog(item);
      if (finishNow == true && mounted) {
        _finish();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Lỗi chụp ảnh TF: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isCapturing = false);
      }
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
                    maxHeight: MediaQuery.of(ctx).size.height * 0.50,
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
              if (item.hasBarcode) ...[
                const SizedBox(height: 10),
                GeneratedBarcodeView(
                  data: item.barcode,
                  height: 44,
                  showText: true,
                  textFontSize: 12,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
              ],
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
                      icon: const Icon(Icons.camera_alt_rounded, size: 18),
                      label: const Text('Chụp tiếp'),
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
                        'Danh sách (${_capturedItems.length})',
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
    final removed = _capturedItems[index];
    setState(() => _capturedItems.removeAt(index));
    await WatermarkService.deleteTfPhotoFiles(
      rawPhotoPath: removed.rawPhotoPath,
      watermarkedPhotoPath: removed.watermarkedPhotoPath,
    );
  }

  void _finish() {
    if (_popping) return;
    _popping = true;
    Navigator.of(context).pop(List<TfProductItem>.from(_capturedItems));
  }

  @override
  Widget build(BuildContext context) {
    final liveLines = _buildLines(_now);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _finish();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _finish,
          ),
          title: const Text('Chụp TF không mã'),
          actions: [
            IconButton(
              tooltip: 'Cập nhật GPS',
              onPressed: _loadingGps ? null : _refreshLocation,
              icon: _loadingGps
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
            IconButton(
              tooltip: 'Đèn Flash',
              onPressed: _cycleFlash,
              icon: Icon(_flashIcon()),
            ),
            if (_cameras.length > 1)
              IconButton(
                tooltip: 'Đổi camera',
                onPressed: _switchCamera,
                icon: const Icon(Icons.cameraswitch_rounded),
              ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_isInitializing)
                    const Center(
                      child: CircularProgressIndicator(
                        color: AppTheme.gs25SkyBlue,
                      ),
                    )
                  else if (_cameraError != null || _controller == null)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.videocam_off,
                              size: 48,
                              color: Colors.white54,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _cameraError ?? 'Camera chưa sẵn sàng',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white70),
                            ),
                            const SizedBox(height: 14),
                            FilledButton(
                              onPressed: _initPermissionsAndCameras,
                              child: const Text('Thử lại'),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final previewSize = _controller!.value.previewSize;
                        final feedW =
                            previewSize?.height ?? constraints.maxWidth;
                        final feedH =
                            previewSize?.width ?? constraints.maxHeight;

                        return GestureDetector(
                          onScaleStart: (_) => _baseZoom = _currentZoom,
                          onScaleUpdate: (details) async {
                            if (_maxZoom <= _minZoom) return;
                            final nextZoom = (_baseZoom * details.scale)
                                .clamp(_minZoom, _maxZoom);
                            try {
                              await _controller!.setZoomLevel(nextZoom);
                              if (mounted) {
                                setState(() => _currentZoom = nextZoom);
                              }
                            } catch (_) {}
                          },
                          child: ClipRect(
                            child: OverflowBox(
                              alignment: Alignment.center,
                              child: FittedBox(
                                fit: BoxFit.cover,
                                child: SizedBox(
                                  width: feedW,
                                  height: feedH,
                                  child: CameraPreview(_controller!),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),

                  // Live real-time watermark preview in bottom-right
                  IgnorePointer(
                    child: WatermarkOverlay(
                      config: _watermarkConfig,
                      lines: liveLines,
                      deviceOrientation: _deviceOrientation,
                      onTap: () {},
                    ),
                  ),

                  // Hint badge at bottom-left where X<qty> will appear
                  Positioned(
                    left: 14,
                    bottom: 14,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: const Color(0xFFFFF5B8)
                                .withValues(alpha: 0.45),
                          ),
                        ),
                        child: const Text(
                          'X?',
                          style: TextStyle(
                            fontFamily: 'SVNArial',
                            color: Color(0xFFFFF5B8),
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),

                  if (_showShutterFlash)
                    Container(color: Colors.white.withValues(alpha: 0.7)),
                ],
              ),
            ),

            // Bottom shutter & captured items tray
            Container(
              color: const Color(0xFF101C2C),
              padding: EdgeInsets.fromLTRB(
                14,
                10,
                14,
                14 + MediaQuery.of(context).padding.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_capturedItems.isNotEmpty) ...[
                    SizedBox(
                      height: 40,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _capturedItems.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, index) {
                          final revIndex = _capturedItems.length - 1 - index;
                          final item = _capturedItems[revIndex];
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
                                  : 'Ảnh #${revIndex + 1}',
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
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Chụp sản phẩm không rõ mã\nGắn X số lượng & Real-time',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: _isCapturing ? null : _captureAndPrompt,
                        child: Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFFFFF5B8),
                              width: 3.5,
                            ),
                          ),
                          padding: const EdgeInsets.all(5),
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _isCapturing
                                  ? Colors.white54
                                  : const Color(0xFFFFF5B8),
                            ),
                            child: _isCapturing
                                ? const Padding(
                                    padding: EdgeInsets.all(14),
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: Color(0xFF101C2C),
                                    ),
                                  )
                                : const Icon(
                                    Icons.camera_alt_rounded,
                                    color: Color(0xFF101C2C),
                                    size: 28,
                                  ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: _capturedItems.isNotEmpty
                              ? FilledButton(
                                  onPressed: _finish,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppTheme.gs25Blue,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                  ),
                                  child: Text(
                                    'Xong (${_capturedItems.length})',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
