import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/watermark_config.dart';

class WatermarkOverlay extends StatelessWidget {
  final WatermarkConfig config;
  final List<String> lines;
  final DeviceOrientation deviceOrientation;
  final VoidCallback onTap;

  const WatermarkOverlay({
    super.key,
    required this.config,
    required this.lines,
    this.deviceOrientation = DeviceOrientation.portraitUp,
    required this.onTap,
  });

  /// Maps the logical corner (e.g. bottomRight) onto the physical portrait
  /// screen corner so that as the user rotates the phone vertically or
  /// horizontally, ONLY the watermark rotates and moves to stay in the
  /// viewer's bottom-right corner.
  Alignment _resolvedAlignment() {
    switch (deviceOrientation) {
      case DeviceOrientation.landscapeLeft:
        // Phone rotated 90° CCW (top points left):
        // viewer's bottom-right == screen's bottom-left
        return switch (config.position) {
          WatermarkPosition.topLeft => Alignment.topRight,
          WatermarkPosition.topRight => Alignment.bottomRight,
          WatermarkPosition.bottomLeft => Alignment.topLeft,
          WatermarkPosition.bottomRight => Alignment.bottomLeft,
        };
      case DeviceOrientation.landscapeRight:
        // Phone rotated 90° CW (top points right):
        // viewer's bottom-right == screen's top-right
        return switch (config.position) {
          WatermarkPosition.topLeft => Alignment.bottomLeft,
          WatermarkPosition.topRight => Alignment.topLeft,
          WatermarkPosition.bottomLeft => Alignment.bottomRight,
          WatermarkPosition.bottomRight => Alignment.topRight,
        };
      case DeviceOrientation.portraitDown:
        return switch (config.position) {
          WatermarkPosition.topLeft => Alignment.bottomRight,
          WatermarkPosition.topRight => Alignment.bottomLeft,
          WatermarkPosition.bottomLeft => Alignment.topRight,
          WatermarkPosition.bottomRight => Alignment.topLeft,
        };
      case DeviceOrientation.portraitUp:
        return config.position.alignment;
    }
  }

  int _quarterTurns() {
    switch (deviceOrientation) {
      case DeviceOrientation.landscapeLeft:
        return 1; // 90° CW so text reads upright when phone is 90° CCW
      case DeviceOrientation.landscapeRight:
        return 3; // 90° CCW so text reads upright when phone is 90° CW
      case DeviceOrientation.portraitDown:
        return 2;
      case DeviceOrientation.portraitUp:
        return 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isEmpty = lines.isEmpty;
    final bool hasBackground = config.backgroundOpacity > 0.01;
    final screenSize = MediaQuery.of(context).size;
    final bool isLandscape =
        deviceOrientation == DeviceOrientation.landscapeLeft ||
            deviceOrientation == DeviceOrientation.landscapeRight;
    final double maxTextWidth =
        (isLandscape ? screenSize.height : screenSize.width) * 0.78;

    return AnimatedAlign(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      alignment: _resolvedAlignment(),
      child: Padding(
        padding: const EdgeInsets.all(10.0),
        child: RotatedBox(
          quarterTurns: _quarterTurns(),
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: onTap,
            child: isEmpty
                ? Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.edit_note, color: Colors.white70, size: 16),
                        SizedBox(width: 6),
                        Text(
                          'Chạm để thêm thông tin',
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                      ],
                    ),
                  )
                : Container(
                    constraints: BoxConstraints(maxWidth: maxTextWidth),
                    padding: hasBackground
                        ? const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          )
                        : EdgeInsets.zero,
                    decoration: hasBackground
                        ? BoxDecoration(
                            color: Colors.black.withValues(
                              alpha: config.backgroundOpacity,
                            ),
                            borderRadius: BorderRadius.circular(6),
                          )
                        : null,
                    child: Text(
                      lines.join('\n'),
                      textAlign: config.position.textAlign,
                      style: config.buildTextStyle(scale: 1.0),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
