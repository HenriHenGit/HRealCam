import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../models/watermark_config.dart';

class WatermarkService {
  /// Burns the configured watermark text directly onto the captured photo and
  /// saves it to the device gallery. Automatically aligns the photo canvas to
  /// 16:9 landscape if the phone was held horizontally and the sensor delivered
  /// a portrait-oriented buffer.
  static Future<String> applyWatermarkAndSave({
    required Uint8List imageBytes,
    required WatermarkConfig config,
    required List<String> lines,
    DeviceOrientation deviceOrientation = DeviceOrientation.portraitUp,
  }) async {
    final codec = await ui.instantiateImageCodec(imageBytes);
    final frame = await codec.getNextFrame();
    final ui.Image originalImage = frame.image;

    final int srcW = originalImage.width;
    final int srcH = originalImage.height;

    final bool wantLandscape =
        deviceOrientation == DeviceOrientation.landscapeLeft ||
            deviceOrientation == DeviceOrientation.landscapeRight;
    final bool srcIsPortrait = srcH > srcW;

    // Determine whether we need to rotate the source image so the output matches
    // the physical way the user held the phone (16:9 landscape vs 9:16 portrait).
    int rotateQuarterTurns = 0;
    if (wantLandscape && srcIsPortrait) {
      // landscapeLeft (top points left) needs 90° CCW (-90° = 3 turns CW)
      // landscapeRight (top points right) needs 90° CW (1 turn CW)
      rotateQuarterTurns =
          deviceOrientation == DeviceOrientation.landscapeLeft ? 3 : 1;
    } else if (!wantLandscape && !srcIsPortrait) {
      rotateQuarterTurns = 1;
    }

    final int outW = (rotateQuarterTurns % 2 == 1) ? srcH : srcW;
    final int outH = (rotateQuarterTurns % 2 == 1) ? srcW : srcH;
    final double imgWidth = outW.toDouble();
    final double imgHeight = outH.toDouble();

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, imgWidth, imgHeight));

    // Draw original photo upright at full resolution
    canvas.save();
    if (rotateQuarterTurns == 1) {
      canvas.translate(imgWidth, 0);
      canvas.rotate(math.pi / 2);
    } else if (rotateQuarterTurns == 2) {
      canvas.translate(imgWidth, imgHeight);
      canvas.rotate(math.pi);
    } else if (rotateQuarterTurns == 3) {
      canvas.translate(0, imgHeight);
      canvas.rotate(-math.pi / 2);
    }
    canvas.drawImage(originalImage, Offset.zero, Paint());
    canvas.restore();

    if (lines.isNotEmpty) {
      // Use the shorter side as reference so text looks consistent in both 9:16 and 16:9
      final double shortSide = math.min(imgWidth, imgHeight);
      final double scale = (shortSide / 390.0).clamp(1.0, 12.0);
      final bool hasBackground = config.backgroundOpacity > 0.01;
      final double paddingH = hasBackground ? 10.0 * scale : 0.0;
      final double paddingV = hasBackground ? 6.0 * scale : 0.0;
      final double margin = 14.0 * scale;
      final double maxBoxWidth = imgWidth * 0.88;

      final textPainter = TextPainter(
        text: TextSpan(
          text: lines.join('\n'),
          style: config.buildTextStyle(scale: scale),
        ),
        textDirection: TextDirection.ltr,
        textAlign: config.position.textAlign,
      );

      textPainter.layout(maxWidth: maxBoxWidth - paddingH * 2);

      final double boxWidth = textPainter.width + paddingH * 2;
      final double boxHeight = textPainter.height + paddingV * 2;

      double boxLeft;
      double boxTop;

      switch (config.position) {
        case WatermarkPosition.topLeft:
          boxLeft = margin;
          boxTop = margin;
          break;
        case WatermarkPosition.topRight:
          boxLeft = imgWidth - boxWidth - margin;
          boxTop = margin;
          break;
        case WatermarkPosition.bottomLeft:
          boxLeft = margin;
          boxTop = imgHeight - boxHeight - margin;
          break;
        case WatermarkPosition.bottomRight:
          boxLeft = imgWidth - boxWidth - margin;
          boxTop = imgHeight - boxHeight - margin;
          break;
      }

      if (hasBackground) {
        final bgRect = RRect.fromRectAndRadius(
          Rect.fromLTWH(boxLeft, boxTop, boxWidth, boxHeight),
          Radius.circular(6.0 * scale),
        );
        final bgPaint = Paint()
          ..color = Colors.black.withValues(alpha: config.backgroundOpacity);
        canvas.drawRRect(bgRect, bgPaint);
      }

      textPainter.paint(
        canvas,
        Offset(boxLeft + paddingH, boxTop + paddingV),
      );
    }

    final picture = recorder.endRecording();
    final ui.Image finalImage = await picture.toImage(outW, outH);

    final ByteData? byteData =
        await finalImage.toByteData(format: ui.ImageByteFormat.png);
    originalImage.dispose();
    finalImage.dispose();

    if (byteData == null) {
      throw Exception('Không thể xuất dữ liệu ảnh sau khi gắn watermark.');
    }

    final pngBytes = byteData.buffer.asUint8List();
    final tempDir = await getTemporaryDirectory();
    final fileName = 'TS_${DateTime.now().millisecondsSinceEpoch}.png';
    final file = File('${tempDir.path}/$fileName');
    await file.writeAsBytes(pngBytes, flush: true);

    await Gal.putImage(file.path, album: 'HRealCam');

    return file.path;
  }

  static Future<Directory> _ensureTfPhotoDir() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final tfDir = Directory('${docsDir.path}/tf_photos');
    if (!await tfDir.exists()) {
      await tfDir.create(recursive: true);
    }
    return tfDir;
  }

  /// Saves the unwatermarked captured frame persistently so editing the TF
  /// quantity later can cleanly re-render the watermark without double-drawing.
  static Future<String> saveRawTfPhoto({
    required Uint8List imageBytes,
    required String itemId,
  }) async {
    final tfDir = await _ensureTfPhotoDir();
    final file = File('${tfDir.path}/RAW_$itemId.jpg');
    await file.writeAsBytes(imageBytes, flush: true);
    return file.path;
  }

  /// Burns the real-time info at the bottom-right corner and `"X<quantity>"`
  /// at the bottom-left corner in balanced proportions (warm yellow-white with
  /// subtle shadow), saves persistently for TF list/PDF, and optionally saves
  /// to the device gallery.
  static Future<String> applyTfWatermarkAndSave({
    required Uint8List imageBytes,
    required WatermarkConfig config,
    required List<String> lines,
    required int quantity,
    required String itemId,
    DeviceOrientation deviceOrientation = DeviceOrientation.portraitUp,
    String? previousWatermarkedPath,
    bool saveToGallery = true,
  }) async {
    final codec = await ui.instantiateImageCodec(imageBytes);
    final frame = await codec.getNextFrame();
    final ui.Image originalImage = frame.image;

    final int srcW = originalImage.width;
    final int srcH = originalImage.height;

    final bool wantLandscape =
        deviceOrientation == DeviceOrientation.landscapeLeft ||
            deviceOrientation == DeviceOrientation.landscapeRight;
    final bool srcIsPortrait = srcH > srcW;

    int rotateQuarterTurns = 0;
    if (wantLandscape && srcIsPortrait) {
      rotateQuarterTurns =
          deviceOrientation == DeviceOrientation.landscapeLeft ? 3 : 1;
    } else if (!wantLandscape && !srcIsPortrait) {
      rotateQuarterTurns = 1;
    }

    final int outW = (rotateQuarterTurns % 2 == 1) ? srcH : srcW;
    final int outH = (rotateQuarterTurns % 2 == 1) ? srcW : srcH;
    final double imgWidth = outW.toDouble();
    final double imgHeight = outH.toDouble();

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, imgWidth, imgHeight));

    canvas.save();
    if (rotateQuarterTurns == 1) {
      canvas.translate(imgWidth, 0);
      canvas.rotate(math.pi / 2);
    } else if (rotateQuarterTurns == 2) {
      canvas.translate(imgWidth, imgHeight);
      canvas.rotate(math.pi);
    } else if (rotateQuarterTurns == 3) {
      canvas.translate(0, imgHeight);
      canvas.rotate(-math.pi / 2);
    }
    canvas.drawImage(originalImage, Offset.zero, Paint());
    canvas.restore();

    final double shortSide = math.min(imgWidth, imgHeight);
    final double scale = (shortSide / 390.0).clamp(1.0, 12.0);
    final double margin = 14.0 * scale;
    final double centerGap = 16.0 * scale;

    // 1. Bottom-left "X<quantity>" label: warm yellow-white with subtle shadow,
    //    auto-balanced size so 1-2 digits, 3 digits, or 4+ digits stay harmonious
    //    beside the bottom-right real-time block.
    final qtyText = 'X$quantity';
    final double baseQtyFontSize = qtyText.length <= 3
        ? 36.0
        : (qtyText.length == 4 ? 32.0 : 28.0);

    final qtyPainter = TextPainter(
      text: TextSpan(
        text: qtyText,
        style: TextStyle(
          fontFamily: config.font.fontFamily,
          color: const Color(0xFFFFF5B8),
          fontSize: baseQtyFontSize * scale,
          fontWeight: FontWeight.w700,
          height: 1.0,
          letterSpacing: 0.4 * scale,
          fontFeatures: const [FontFeature.tabularFigures()],
          shadows: [
            Shadow(
              color: Colors.black.withValues(alpha: 0.88),
              blurRadius: 3.0 * scale,
              offset: Offset(1.2 * scale, 1.2 * scale),
            ),
            Shadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 6.0 * scale,
              offset: Offset.zero,
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.left,
    );
    qtyPainter.layout(maxWidth: imgWidth * 0.42);

    final double qtyLeft = margin;
    final double qtyTop =
        (imgHeight - qtyPainter.height - margin).clamp(margin, imgHeight);
    qtyPainter.paint(canvas, Offset(qtyLeft, qtyTop));

    // 2. Bottom-right real-time info (balanced font size alongside left X<qty>)
    if (lines.isNotEmpty) {
      final bool hasBackground = config.backgroundOpacity > 0.01;
      final double paddingH = hasBackground ? 10.0 * scale : 0.0;
      final double paddingV = hasBackground ? 6.0 * scale : 0.0;

      final double balancedRealtimeFont =
          math.min(config.fontSize, 14.0) * scale;
      final TextStyle realtimeStyle = config
          .buildTextStyle(scale: scale)
          .copyWith(fontSize: balancedRealtimeFont);

      final double availableRightWidth = math.max(
        imgWidth * 0.50,
        imgWidth - margin * 2 - qtyPainter.width - centerGap,
      );

      final textPainter = TextPainter(
        text: TextSpan(
          text: lines.join('\n'),
          style: realtimeStyle,
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.right,
      );
      textPainter.layout(maxWidth: availableRightWidth - paddingH * 2);

      final double boxWidth = textPainter.width + paddingH * 2;
      final double boxHeight = textPainter.height + paddingV * 2;
      final double boxLeft = imgWidth - boxWidth - margin;
      final double boxTop = imgHeight - boxHeight - margin;

      if (hasBackground) {
        final bgRect = RRect.fromRectAndRadius(
          Rect.fromLTWH(boxLeft, boxTop, boxWidth, boxHeight),
          Radius.circular(6.0 * scale),
        );
        final bgPaint = Paint()
          ..color = Colors.black.withValues(alpha: config.backgroundOpacity);
        canvas.drawRRect(bgRect, bgPaint);
      }

      textPainter.paint(
        canvas,
        Offset(boxLeft + paddingH, boxTop + paddingV),
      );
    }

    final picture = recorder.endRecording();
    final ui.Image finalImage = await picture.toImage(outW, outH);

    final ByteData? byteData =
        await finalImage.toByteData(format: ui.ImageByteFormat.png);
    originalImage.dispose();
    finalImage.dispose();

    if (byteData == null) {
      throw Exception('Không thể xuất dữ liệu ảnh TF sau khi gắn watermark.');
    }

    final pngBytes = byteData.buffer.asUint8List();
    final tfDir = await _ensureTfPhotoDir();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final file = File('${tfDir.path}/TF_${itemId}_$stamp.png');
    await file.writeAsBytes(pngBytes, flush: true);

    if (previousWatermarkedPath != null &&
        previousWatermarkedPath.isNotEmpty &&
        previousWatermarkedPath != file.path) {
      try {
        final prev = File(previousWatermarkedPath);
        if (await prev.exists()) {
          await prev.delete();
        }
      } catch (_) {}
    }

    if (saveToGallery) {
      try {
        await Gal.putImage(file.path, album: 'HRealCam');
      } catch (_) {
        // Gallery save is best-effort so TF scanning still succeeds offline/without gallery permission
      }
    }

    return file.path;
  }

  static Future<void> deleteTfPhotoFiles({
    String? rawPhotoPath,
    String? watermarkedPhotoPath,
  }) async {
    for (final path in [rawPhotoPath, watermarkedPhotoPath]) {
      if (path == null || path.isEmpty) continue;
      try {
        final file = File(path);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {}
    }
  }
}
