import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../theme/app_theme.dart';

class BarcodeScanScreen extends StatefulWidget {
  final bool allowDuplicates;
  final String Function(int count)? doneButtonLabelBuilder;

  const BarcodeScanScreen({
    super.key,
    this.allowDuplicates = false,
    this.doneButtonLabelBuilder,
  });

  @override
  State<BarcodeScanScreen> createState() => _BarcodeScanScreenState();
}

class _BarcodeScanScreenState extends State<BarcodeScanScreen> {
  final MobileScannerController _scannerController = MobileScannerController(
    detectionSpeed: DetectionSpeed.unrestricted,
    facing: CameraFacing.back,
    cameraResolution: const Size(1920, 1080),
  );

  // ValueNotifiers keep MobileScanner completely isolated from rebuilds/resizes
  final ValueNotifier<List<String>> _scannedCodes = ValueNotifier<List<String>>([]);
  final ValueNotifier<bool> _justScannedFlash = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _torchOn = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _autoCapture = ValueNotifier<bool>(true);
  final ValueNotifier<double> _zoomFactor = ValueNotifier<double>(0.0);
  final ValueNotifier<String?> _aimedCode = ValueNotifier<String?>(null);

  String? _stableCandidate;
  int _stableCount = 0;
  DateTime? _globalPauseUntil;
  Timer? _aimClearTimer;
  bool _popping = false;

  @override
  void dispose() {
    _aimClearTimer?.cancel();
    _scannerController.dispose();
    _scannedCodes.dispose();
    _justScannedFlash.dispose();
    _torchOn.dispose();
    _autoCapture.dispose();
    _zoomFactor.dispose();
    _aimedCode.dispose();
    super.dispose();
  }

  /// Returns the distance from vertical center (0.0 = dead center on laser line)
  /// if the barcode's center is strictly inside the yellow target box; otherwise null.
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

    // Tight vertical band matching the yellow rectangle in the center of the screen
    if (screenY < 0.39 || screenY > 0.61 || screenX < 0.08 || screenX > 0.92) {
      return null;
    }
    return (screenY - 0.5).abs();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_popping || !mounted) return;

    // Pick the single barcode strictly inside the yellow box & closest to the red line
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

    // Require 3 consecutive identical reads to eliminate blurry/partial misreads
    if (_stableCandidate == bestRaw) {
      _stableCount++;
    } else {
      _stableCandidate = bestRaw;
      _stableCount = 1;
    }

    if (_stableCount < 3) return;

    // Show live aimed barcode below the yellow box
    _aimedCode.value = bestRaw;
    _aimClearTimer?.cancel();
    _aimClearTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) _aimedCode.value = null;
    });

    // If manual tap mode is active, wait for the user to tap "+ Lấy mã này"
    if (!_autoCapture.value) return;

    // Global cooldown after a successful capture so user has time to move to next barcode
    final now = DateTime.now();
    if (_globalPauseUntil != null && now.isBefore(_globalPauseUntil!)) {
      return;
    }

    if (!widget.allowDuplicates && _scannedCodes.value.contains(bestRaw)) {
      return;
    }

    _commitCode(bestRaw);
  }

  void _commitCode(String code) {
    if (!widget.allowDuplicates && _scannedCodes.value.contains(code)) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Mã $code đã có trong danh sách'),
          duration: const Duration(milliseconds: 900),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    HapticFeedback.mediumImpact();
    final updated = [..._scannedCodes.value, code];
    _scannedCodes.value = updated;
    _globalPauseUntil = DateTime.now().add(const Duration(milliseconds: 1200));
    _stableCandidate = null;
    _stableCount = 0;

    _justScannedFlash.value = true;
    Future.delayed(const Duration(milliseconds: 350), () {
      if (mounted) _justScannedFlash.value = false;
    });

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã lưu (${updated.length}): $code'),
        duration: const Duration(milliseconds: 900),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _removeCode(int index) {
    final next = List<String>.from(_scannedCodes.value);
    next.removeAt(index);
    _scannedCodes.value = next;
  }

  void _finishScanning() {
    if (_popping) return;
    _popping = true;
    Navigator.of(context).pop(List<String>.from(_scannedCodes.value));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('Quét Barcode'),
        actions: [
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
          // Fixed-height mode bar
          Container(
            height: 48,
            color: const Color(0xFF101C2C),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: ValueListenableBuilder<bool>(
              valueListenable: _autoCapture,
              builder: (_, isAuto, _) => Row(
                children: [
                  Icon(
                    isAuto ? Icons.center_focus_strong : Icons.touch_app,
                    size: 18,
                    color: AppTheme.gs25SkyBlue,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isAuto
                          ? 'Tự động lưu khi giữ đúng khung'
                          : 'Chế độ thủ công (ngắm rồi bấm lưu)',
                      style: const TextStyle(fontSize: 13, color: Colors.white),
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

          // Live scanner area — fixed size, never rebuilds on detection
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(
                  controller: _scannerController,
                  onDetect: _onDetect,
                ),

                // Center target box with darkened top/bottom mask
                IgnorePointer(
                  child: ValueListenableBuilder<bool>(
                    valueListenable: _justScannedFlash,
                    builder: (_, flash, _) => LayoutBuilder(
                      builder: (_, constraints) {
                        final boxW =
                            (constraints.maxWidth * 0.84).clamp(240.0, 340.0);
                        final boxH =
                            (constraints.maxHeight * 0.22).clamp(96.0, 130.0);
                        final rect = Rect.fromCenter(
                          center: Offset(
                            constraints.maxWidth / 2,
                            constraints.maxHeight / 2,
                          ),
                          width: boxW,
                          height: boxH,
                        );
                        return CustomPaint(
                          painter: _ScanMaskPainter(
                            scanRect: rect,
                            borderColor: flash
                                ? Colors.greenAccent
                                : AppTheme.gs25SkyBlue,
                          ),
                        );
                      },
                    ),
                  ),
                ),

                // Live aimed barcode pill + manual capture button
                Positioned(
                  bottom: 58,
                  left: 16,
                  right: 16,
                  child: ValueListenableBuilder<String?>(
                    valueListenable: _aimedCode,
                    builder: (_, aimed, _) => ValueListenableBuilder<bool>(
                      valueListenable: _autoCapture,
                      builder: (_, isAuto, _) {
                        if (aimed == null) {
                          return const Text(
                            'Đưa đúng mã vạch vào giữa khung xanh',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12.5,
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
                                color: AppTheme.gs25SkyBlue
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
                                    color: AppTheme.gs25SkyBlue,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13.5,
                                  ),
                                ),
                                if (!isAuto) ...[
                                  const SizedBox(width: 10),
                                  FilledButton.tonal(
                                    onPressed: () => _commitCode(aimed),
                                    style: FilledButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                    ),
                                    child: const Text('+ Lưu mã'),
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
                  bottom: 8,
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
              ],
            ),
          ),

          // FIXED-HEIGHT bottom tray so MobileScanner height NEVER changes
          Container(
            height: 122,
            color: const Color(0xFF101C2C),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            child: ValueListenableBuilder<List<String>>(
              valueListenable: _scannedCodes,
              builder: (_, codes, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 40,
                    child: codes.isEmpty
                        ? const Center(
                            child: Text(
                              'Các mã đã quét sẽ hiện liên tiếp tại đây...',
                              style: TextStyle(
                                color: Colors.white54,
                                fontSize: 12.5,
                              ),
                            ),
                          )
                        : ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: codes.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (_, index) {
                              final revIndex = codes.length - 1 - index;
                              final code = codes[revIndex];
                              return InputChip(
                                label: Text(
                                  '${revIndex + 1}. $code',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                onDeleted: () => _removeCode(revIndex),
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: codes.isEmpty ? null : _finishScanning,
                      icon: const Icon(Icons.qr_code_2),
                      label: Text(
                        codes.isEmpty
                            ? 'Chưa quét được mã nào'
                            : (widget.doneButtonLabelBuilder != null
                                ? widget.doneButtonLabelBuilder!(codes.length)
                                : 'Tạo ${codes.length} mã QR'),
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
    );
  }
}

class _ScanMaskPainter extends CustomPainter {
  final Rect scanRect;
  final Color borderColor;

  const _ScanMaskPainter({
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
      Paint()..color = Colors.black.withValues(alpha: 0.55),
    );

    canvas.drawRRect(
      cutout,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    // Center red aiming line
    final midY = scanRect.center.dy;
    canvas.drawLine(
      Offset(scanRect.left + 16, midY),
      Offset(scanRect.right - 16, midY),
      Paint()
        ..color = borderColor == Colors.greenAccent
            ? Colors.greenAccent
            : Colors.redAccent.withValues(alpha: 0.8)
        ..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(covariant _ScanMaskPainter oldDelegate) =>
      oldDelegate.scanRect != scanRect ||
      oldDelegate.borderColor != borderColor;
}
