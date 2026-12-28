import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/watermark_config.dart';
import '../services/camera_lens_service.dart';
import '../services/location_service.dart';
import '../services/orientation_service.dart';
import '../services/watermark_service.dart';
import '../theme/app_theme.dart';
import '../widgets/edit_info_sheet.dart';
import '../widgets/tf_quantity_sheet.dart';
import '../widgets/watermark_overlay.dart';
import 'photo_preview_screen.dart';

class CameraScreen extends StatefulWidget {
  final VoidCallback? onOpenDrawer;
  final ValueChanged<bool>? onCapturingChanged;

  const CameraScreen({
    super.key,
    this.onOpenDrawer,
    this.onCapturingChanged,
  });

  @override
  State<CameraScreen> createState() => CameraScreenState();
}

class CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  List<CameraDescription> _cameras = [];
  CameraController? _controller;
  int _selectedCameraIndex = 0;

  WatermarkConfig _config = const WatermarkConfig();
  DateTime _now = DateTime.now();
  Timer? _clockTimer;

  String _autoAddress = '';
  String _autoArea = '';
  String _autoCity = '';
  bool _loadingGps = false;

  bool _isInitializing = true;
  bool _isCapturing = false;
  bool _showShutterFlash = false;
  bool _quickTfEnabled = false;
  String? _cameraError;
  String? _lastCapturedPath;

  FlashMode _flashMode = FlashMode.off;
  double _currentZoom = 1.0;
  double _minZoom = 1.0;
  double _maxZoom = 1.0;
  double _baseZoom = 1.0;

  List<NativeCameraLensInfo> _nativeBackLenses = const [];
  List<CameraLensPreset> _lensPresets = const [];
  String? _activeLensLabel;
  int _primaryBackCameraIndex = 0;
  int _primaryFrontCameraIndex = -1;

  Offset? _focusPoint;
  Timer? _focusHideTimer;
  DeviceOrientation _deviceOrientation = DeviceOrientation.portraitUp;
  StreamSubscription<DeviceOrientation>? _orientationSub;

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
    _bootstrap();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _orientationSub?.cancel();
    _clockTimer?.cancel();
    _focusHideTimer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  void _resetConfigToDefault() {
    if (mounted) {
      setState(() {
        _config = const WatermarkConfig();
        _quickTfEnabled = false;
      });
    } else {
      _config = const WatermarkConfig();
      _quickTfEnabled = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _resetConfigToDefault();
    }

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

    final camStatus = await Permission.camera.request();
    if (!camStatus.isGranted) {
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _cameraError = 'Ứng dụng cần quyền Camera để chụp ảnh.';
        });
      }
      return;
    }

    try {
      _cameras = List<CameraDescription>.from(await availableCameras());
      _nativeBackLenses = await CameraLensService.getBackCameraLenses();

      // Merge any probed auxiliary rear lenses (e.g. Xiaomi 0.6x ultra-wide ID "21")
      // so Camera2 can open them directly when tapped.
      for (final lens in _nativeBackLenses) {
        if (!_cameras.any((c) => c.name == lens.id)) {
          _cameras.add(
            CameraDescription(
              name: lens.id,
              lensDirection: CameraLensDirection.back,
              sensorOrientation: lens.sensorOrientation,
            ),
          );
        }
      }

      if (_cameras.isEmpty) {
        if (mounted) {
          setState(() {
            _isInitializing = false;
            _cameraError = 'Không tìm thấy camera trên thiết bị.';
          });
        }
        return;
      }

      final backCameras = _cameras
          .where((c) => c.lensDirection == CameraLensDirection.back)
          .toList();
      final preferredBackId = CameraLensService.pickPrimaryBackCameraId(
        availableBackIds: backCameras.map((c) => c.name).toList(),
        nativeBackLenses: _nativeBackLenses,
      );
      _primaryBackCameraIndex =
          _cameras.indexWhere((c) => c.name == preferredBackId);
      if (_primaryBackCameraIndex < 0) {
        _primaryBackCameraIndex = _cameras.indexWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
        );
      }
      if (_primaryBackCameraIndex < 0) _primaryBackCameraIndex = 0;

      _primaryFrontCameraIndex = _cameras.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
      );
      _selectedCameraIndex = _primaryBackCameraIndex;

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

  Future<void> _initCamera(
    CameraDescription description, {
    double initialZoom = 1.0,
    String? presetLabel,
  }) async {
    final prevController = _controller;
    _controller = null;
    await prevController?.dispose();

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
      final targetZoom = initialZoom.clamp(_minZoom, _maxZoom);
      _currentZoom = targetZoom;
      try {
        await controller.setZoomLevel(targetZoom);
      } catch (_) {
        _currentZoom = _minZoom;
      }
      try {
        await controller.setFlashMode(_flashMode);
      } catch (_) {
        _flashMode = FlashMode.off;
      }

      final isRear = description.lensDirection == CameraLensDirection.back;
      final backIds = _cameras
          .where((c) => c.lensDirection == CameraLensDirection.back)
          .map((c) => c.name)
          .toList();
      final presets = isRear
          ? CameraLensService.buildRearPresets(
              activeCameraId: description.name,
              minZoom: _minZoom,
              maxZoom: _maxZoom,
              availableBackIds: backIds,
              nativeBackLenses: _nativeBackLenses,
            )
          : <CameraLensPreset>[];

      if (mounted) {
        setState(() {
          _controller = controller;
          _isInitializing = false;
          _cameraError = null;
          if (isRear) {
            // Preserve the discovered rear lens bar when switching between physical rear IDs
            if (_lensPresets.isEmpty ||
                description.name == _cameras[_primaryBackCameraIndex].name) {
              _lensPresets = presets;
            }
            _activeLensLabel = presetLabel ?? '1x';
          } else {
            _lensPresets = const [];
            _activeLensLabel = null;
          }
        });
      }
    } catch (e) {
      await controller.dispose();
      // If an auxiliary probed lens (e.g. ultra-wide) is blocked by OEM firmware,
      // fall back cleanly to the primary 1x back camera instead of showing an error screen.
      if (description.name != _cameras[_primaryBackCameraIndex].name) {
        _selectedCameraIndex = _primaryBackCameraIndex;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Hệ điều hành máy chặn app ngoài mở ống kính ${presetLabel ?? description.name}',
              ),
              duration: const Duration(seconds: 2),
            ),
          );
        }
        await _initCamera(_cameras[_primaryBackCameraIndex]);
        return;
      }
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

    final result = await LocationService.getCurrentLocation();
    if (!mounted) return;

    setState(() {
      _loadingGps = false;
      if (result.streetAddress.isNotEmpty) {
        _autoAddress = result.streetAddress;
      }
      if (result.area.isNotEmpty) {
        _autoArea = result.area;
      }
      if (result.shortCity.isNotEmpty) {
        _autoCity = result.shortCity;
      }
    });
  }

  Future<void> _selectLensPreset(CameraLensPreset preset) async {
    final controller = _controller;
    if (controller == null || _isCapturing) return;

    final currentDesc = _cameras[_selectedCameraIndex];
    final targetId = preset.cameraId ?? currentDesc.name;

    if (targetId != currentDesc.name) {
      final targetIdx = _cameras.indexWhere((c) => c.name == targetId);
      if (targetIdx >= 0) {
        setState(() {
          _isInitializing = true;
          _selectedCameraIndex = targetIdx;
          _activeLensLabel = preset.label;
        });
        await _initCamera(
          _cameras[targetIdx],
          initialZoom: preset.zoomLevel,
          presetLabel: preset.label,
        );
        return;
      }
    }

    final clamped = preset.zoomLevel.clamp(_minZoom, _maxZoom);
    try {
      await controller.setZoomLevel(clamped);
      if (mounted) {
        setState(() {
          _currentZoom = clamped;
          _activeLensLabel = preset.label;
        });
      }
    } catch (_) {}
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _isCapturing) return;
    setState(() => _isInitializing = true);
    final isCurrentlyBack =
        _cameras[_selectedCameraIndex].lensDirection == CameraLensDirection.back;
    if (isCurrentlyBack && _primaryFrontCameraIndex >= 0) {
      _selectedCameraIndex = _primaryFrontCameraIndex;
    } else {
      _selectedCameraIndex = _primaryBackCameraIndex;
    }
    await _initCamera(_cameras[_selectedCameraIndex]);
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
      if (mounted) {
        setState(() => _flashMode = next);
      }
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

  Future<void> _onTapFocus(
    TapDownDetails details,
    BoxConstraints constraints,
  ) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    final dx = (details.localPosition.dx / constraints.maxWidth).clamp(0.0, 1.0);
    final dy =
        (details.localPosition.dy / constraints.maxHeight).clamp(0.0, 1.0);

    try {
      await controller.setFocusPoint(Offset(dx, dy));
      await controller.setExposurePoint(Offset(dx, dy));
    } catch (_) {}

    setState(() => _focusPoint = details.localPosition);
    _focusHideTimer?.cancel();
    _focusHideTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _focusPoint = null);
    });
  }

  Future<void> _openEditInfoSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EditInfoSheet(
        initialConfig: _config,
        autoAddress: _autoAddress,
        autoArea: _autoArea,
        autoCity: _autoCity,
        onConfigChanged: (updated) {
          if (mounted) {
            setState(() => _config = updated);
          }
        },
        onRefreshGps: _refreshLocation,
      ),
    );
  }

  Future<void> capturePhoto() async {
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
    widget.onCapturingChanged?.call(true);

    Future.delayed(const Duration(milliseconds: 120), () {
      if (mounted) setState(() => _showShutterFlash = false);
    });

    try {
      final xFile = await controller.takePicture();
      final bytes = await xFile.readAsBytes();

      final captureTime = DateTime.now();
      final captureLines = _config.buildLines(
        now: captureTime,
        autoAddress: _autoAddress,
        autoArea: _autoArea,
        autoCity: _autoCity,
      );

      String savedPath;
      int? tfQty;

      if (_quickTfEnabled) {
        if (!mounted) return;
        final tfResult = await showTfQuantitySheet(
          context,
          initialBarcode: '',
          initialQuantity: 1,
          allowEditBarcode: false,
          allowEmptyBarcode: true,
          showBarcodeSection: false,
          capturedImageBytes: bytes,
          title: 'Nhập số lượng TF',
          confirmLabel: 'Lưu ảnh TF',
        );
        if (tfResult == null || !mounted) {
          return;
        }
        tfQty = tfResult.quantity;
        savedPath = await WatermarkService.applyTfWatermarkAndSave(
          imageBytes: bytes,
          config: _config,
          lines: captureLines,
          quantity: tfQty,
          itemId: 'quick_${captureTime.millisecondsSinceEpoch}',
          deviceOrientation: _deviceOrientation,
          saveToGallery: true,
        );
      } else {
        savedPath = await WatermarkService.applyWatermarkAndSave(
          imageBytes: bytes,
          config: _config,
          lines: captureLines,
          deviceOrientation: _deviceOrientation,
        );
      }

      if (!mounted) return;
      setState(() {
        _lastCapturedPath = savedPath;
      });

      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.greenAccent, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tfQty != null
                      ? 'Đã lưu ảnh TF (X$tfQty) vào thư viện điện thoại'
                      : 'Đã lưu ảnh vào thư viện điện thoại',
                ),
              ),
            ],
          ),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Lỗi khi chụp/lưu ảnh: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isCapturing = false);
      }
      widget.onCapturingChanged?.call(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF0B121B) : const Color(0xFFF5F9FD);
    final barFg = isDark ? Colors.white : const Color(0xFF0E1B2A);
    final hasLoc =
        _autoAddress.isNotEmpty || _autoArea.isNotEmpty || _autoCity.isNotEmpty;
    final bottomSpace = 86.0 + MediaQuery.of(context).padding.bottom;

    final liveLines = _config.buildLines(
      now: _now,
      autoAddress: _autoAddress,
      autoArea: _autoArea,
      autoCity: _autoCity,
    );

    return Container(
      color: bg,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Clean Best-Flutter-UI-Templates inspired header bar (never clips on narrow screens)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 8, 8),
              child: Row(
                children: [
                  if (widget.onOpenDrawer != null)
                    IconButton(
                      tooltip: 'Menu',
                      visualDensity: VisualDensity.compact,
                      constraints:
                          const BoxConstraints(minWidth: 34, minHeight: 34),
                      padding: EdgeInsets.zero,
                      onPressed: widget.onOpenDrawer,
                      icon: Icon(Icons.menu_rounded, color: barFg, size: 22),
                    ),
                  const SizedBox(width: 2),
                  const Text(
                    'HRealCam',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.1,
                    ),
                  ),
                  const Spacer(),
                  if (_lastCapturedPath != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: GestureDetector(
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => PhotoPreviewScreen(
                                imagePath: _lastCapturedPath!,
                              ),
                            ),
                          );
                        },
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(7),
                            border: Border.all(
                              color: scheme.primary,
                              width: 1.5,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Image.file(
                            File(_lastCapturedPath!),
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                  if (_cameras.length > 1)
                    IconButton(
                      tooltip: 'Đổi camera',
                      visualDensity: VisualDensity.compact,
                      constraints:
                          const BoxConstraints(minWidth: 32, minHeight: 32),
                      padding: EdgeInsets.zero,
                      onPressed: _switchCamera,
                      icon: Icon(
                        Icons.cameraswitch_rounded,
                        color: barFg,
                        size: 19,
                      ),
                    ),
                  IconButton(
                    tooltip: 'Đèn Flash',
                    visualDensity: VisualDensity.compact,
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    padding: EdgeInsets.zero,
                    onPressed: _cycleFlash,
                    icon: Icon(_flashIcon(), color: barFg, size: 19),
                  ),
                  Tooltip(
                    message: _quickTfEnabled
                        ? 'Tắt chế độ TF nhanh'
                        : 'Bật chế độ TF nhanh (hỏi số lượng X khi chụp)',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        setState(() => _quickTfEnabled = !_quickTfEnabled);
                        ScaffoldMessenger.of(context).hideCurrentSnackBar();
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              _quickTfEnabled
                                  ? 'Đã bật TF nhanh: chụp sẽ hỏi số lượng X'
                                  : 'Đã tắt chế độ TF nhanh',
                            ),
                            duration: const Duration(milliseconds: 1300),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _quickTfEnabled
                              ? const Color(0xFF101C2C)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _quickTfEnabled
                                ? const Color(0xFFFFF5B8)
                                : barFg.withValues(alpha: 0.35),
                            width: _quickTfEnabled ? 1.4 : 1.0,
                          ),
                        ),
                        child: Text(
                          'TF',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.3,
                            color: _quickTfEnabled
                                ? const Color(0xFFFFF5B8)
                                : barFg,
                          ),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Lưới căn khung',
                    visualDensity: VisualDensity.compact,
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    padding: EdgeInsets.zero,
                    onPressed: () {
                      setState(
                        () => _config = _config.copyWith(
                          showGrid: !_config.showGrid,
                        ),
                      );
                    },
                    icon: Icon(
                      _config.showGrid ? Icons.grid_on : Icons.grid_off,
                      color: _config.showGrid ? scheme.primary : barFg,
                      size: 19,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cập nhật GPS',
                    visualDensity: VisualDensity.compact,
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    padding: EdgeInsets.zero,
                    onPressed: _loadingGps ? null : _refreshLocation,
                    icon: _loadingGps
                        ? SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: scheme.primary,
                            ),
                          )
                        : Icon(
                            Icons.my_location,
                            size: 19,
                            color: hasLoc ? AppTheme.gs25SkyBlue : barFg,
                          ),
                  ),
                  const SizedBox(width: 2),
                  FilledButton.icon(
                    onPressed: _openEditInfoSheet,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.gs25Blue,
                      foregroundColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                    ),
                    icon: const Icon(Icons.edit_note, size: 16),
                    label: const Text(
                      'Sửa',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Full rounded camera viewfinder with floating thumb & camera switch
            Expanded(
              child: Padding(
                padding: EdgeInsets.fromLTRB(10, 0, 10, bottomSpace),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.gs25Blue.withValues(
                          alpha: isDark ? 0.18 : 0.16,
                        ),
                        offset: const Offset(0, 6),
                        blurRadius: 18,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: Container(
                      color: Colors.black,
                      child: _buildCameraBody(liveLines),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCameraBody(List<String> liveLines) {
    if (_isInitializing) {
      return const Center(
        child: CircularProgressIndicator(color: AppTheme.gs25SkyBlue),
      );
    }

    if (_cameraError != null || _controller == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.videocam_off, size: 52, color: Colors.white54),
              const SizedBox(height: 12),
              Text(
                _cameraError ?? 'Camera chưa sẵn sàng',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 15),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _initPermissionsAndCameras,
                icon: const Icon(Icons.refresh),
                label: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final previewSize = _controller!.value.previewSize;
        final double feedW = previewSize?.height ?? constraints.maxWidth;
        final double feedH = previewSize?.width ?? constraints.maxHeight;

        return GestureDetector(
          onTapDown: (d) => _onTapFocus(d, constraints),
          onScaleStart: (_) => _baseZoom = _currentZoom,
          onScaleUpdate: (details) async {
            if (_maxZoom <= _minZoom) return;
            final nextZoom =
                (_baseZoom * details.scale).clamp(_minZoom, _maxZoom);
            if ((nextZoom - _currentZoom).abs() > 0.04) {
              try {
                await _controller?.setZoomLevel(nextZoom);
                if (mounted) {
                  setState(() {
                    _currentZoom = nextZoom;
                    _activeLensLabel =
                        CameraLensService.formatZoomLabel(nextZoom);
                  });
                }
              } catch (_) {}
            }
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: feedW,
                  height: feedH,
                  child: CameraPreview(_controller!),
                ),
              ),
              if (_config.showGrid)
                IgnorePointer(
                  child: CustomPaint(painter: _GridPainter()),
                ),
              if (_focusPoint != null)
                Positioned(
                  left: _focusPoint!.dx - 28,
                  top: _focusPoint!.dy - 28,
                  child: IgnorePointer(
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: AppTheme.gs25SkyBlue,
                          width: 2,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
              // Lens / zoom selector bar (ultra-wide, 1x, tele) centered at top
              // so it never overlaps the rotating bottom-right watermark.
              if (_lensPresets.length > 1)
                Positioned(
                  top: 12,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: _buildZoomSelector(),
                  ),
                ),
              // Live watermark overlay: rotates & stays bottom-right when phone tilts
              WatermarkOverlay(
                config: _config,
                lines: liveLines,
                deviceOrientation: _deviceOrientation,
                onTap: _openEditInfoSheet,
              ),
              if (_quickTfEnabled)
                Positioned(
                  left: 12,
                  bottom: 12,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.52),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFFFFF5B8)
                              .withValues(alpha: 0.55),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'TF • X?',
                            style: TextStyle(
                              fontFamily: 'SVNArial',
                              color: Color(0xFFFFF5B8),
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (_showShutterFlash)
                IgnorePointer(
                  child: Container(
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
  Widget _buildZoomSelector() {
    final activeText =
        _activeLensLabel ?? CameraLensService.formatZoomLabel(_currentZoom);
    final bool matchesPreset = _lensPresets.any((p) => p.label == activeText);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.16),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ..._lensPresets.map((preset) {
            final bool isSelected = activeText == preset.label;
            return GestureDetector(
              onTap: () => _selectLensPreset(preset),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                margin: const EdgeInsets.symmetric(horizontal: 2),
                padding: EdgeInsets.symmetric(
                  horizontal: isSelected ? 11 : 8,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppTheme.gs25Blue
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  preset.label,
                  style: TextStyle(
                    color: isSelected
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.85),
                    fontSize: isSelected ? 12.5 : 11.5,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  ),
                ),
              ),
            );
          }),
          if (!matchesPreset)
            Container(
              margin: const EdgeInsets.only(left: 4, right: 2),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: AppTheme.gs25SkyBlue.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                activeText,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = 0.8;

    final thirdW = size.width / 3;
    final thirdH = size.height / 3;

    canvas.drawLine(Offset(thirdW, 0), Offset(thirdW, size.height), paint);
    canvas.drawLine(
      Offset(thirdW * 2, 0),
      Offset(thirdW * 2, size.height),
      paint,
    );
    canvas.drawLine(Offset(0, thirdH), Offset(size.width, thirdH), paint);
    canvas.drawLine(
      Offset(0, thirdH * 2),
      Offset(size.width, thirdH * 2),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
