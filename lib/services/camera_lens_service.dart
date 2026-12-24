import 'dart:io';

import 'package:flutter/services.dart';

class NativeCameraLensInfo {
  final String id;
  final int sensorOrientation;
  final double focalLength;
  final double equiv35mm;
  final double minZoom;
  final double maxZoom;

  const NativeCameraLensInfo({
    required this.id,
    this.sensorOrientation = 90,
    required this.focalLength,
    required this.equiv35mm,
    required this.minZoom,
    required this.maxZoom,
  });

  factory NativeCameraLensInfo.fromMap(Map<dynamic, dynamic> map) {
    return NativeCameraLensInfo(
      id: (map['id'] ?? '').toString(),
      sensorOrientation: ((map['sensorOrientation'] as num?) ?? 90).toInt(),
      focalLength: ((map['focalLength'] as num?) ?? 0.0).toDouble(),
      equiv35mm: ((map['equiv35mm'] as num?) ?? 0.0).toDouble(),
      minZoom: ((map['minZoom'] as num?) ?? 1.0).toDouble(),
      maxZoom: ((map['maxZoom'] as num?) ?? 1.0).toDouble(),
    );
  }
}

class CameraLensPreset {
  final String label;
  final double zoomLevel;
  final String? cameraId;

  const CameraLensPreset({
    required this.label,
    required this.zoomLevel,
    this.cameraId,
  });
}

class CameraLensService {
  static const MethodChannel _channel =
      MethodChannel('com.timestampcam.hrealcam/camera_info');

  static Future<List<NativeCameraLensInfo>> getBackCameraLenses() async {
    if (!Platform.isAndroid) return const [];
    try {
      final raw =
          await _channel.invokeListMethod<dynamic>('getBackCameraLenses');
      if (raw == null) return const [];
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map(NativeCameraLensInfo.fromMap)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Formats a zoom value cleanly for UI pills (e.g. 0.5x, 0.6x, 1x, 2x).
  static String formatZoomLabel(double zoom) {
    if (zoom < 1.0) {
      final rounded = (zoom * 10).round() / 10;
      return '${rounded.toStringAsFixed(1)}x';
    }
    if ((zoom - zoom.roundToDouble()).abs() < 0.05) {
      return '${zoom.round()}x';
    }
    return '${zoom.toStringAsFixed(1)}x';
  }

  /// Picks the best default rear camera ID among [availableBackIds]:
  /// prefers a logical multi-camera that supports ultra-wide zoom (< 0.95)
  /// so 0.6x / 1x / 2x work seamlessly without re-initializing the camera.
  static String pickPrimaryBackCameraId({
    required List<String> availableBackIds,
    required List<NativeCameraLensInfo> nativeBackLenses,
  }) {
    if (availableBackIds.isEmpty) return '0';

    final availableSet = availableBackIds.toSet();
    final matched =
        nativeBackLenses.where((l) => availableSet.contains(l.id)).toList();

    // 1. Prefer a logical multi-camera that natively supports ultra-wide zoom (< 0.95)
    for (final lens in matched) {
      if (lens.minZoom < 0.95) {
        return lens.id;
      }
    }

    // 2. Otherwise pick the standard 1x main lens (equiv 21..32mm) if known
    for (final lens in matched) {
      if (lens.equiv35mm >= 21.0 && lens.equiv35mm <= 32.0) {
        return lens.id;
      }
    }

    return availableBackIds.first;
  }

  /// Builds a clean stock-camera-style lens preset bar:
  /// Ultra-wide (e.g. 0.6x) · Main (1x) · Tele (2x or physical optical tele).
  /// Avoids cluttering the bar with extra digital zoom steps (3x/4x/5x).
  static List<CameraLensPreset> buildRearPresets({
    required String activeCameraId,
    required double minZoom,
    required double maxZoom,
    required List<String> availableBackIds,
    required List<NativeCameraLensInfo> nativeBackLenses,
  }) {
    final presets = <CameraLensPreset>[];
    bool hasUltraWide = false;
    bool hasOpticalTele = false;

    final availableSet = availableBackIds.toSet();
    final openableLenses = nativeBackLenses
        .where((l) => availableSet.isEmpty || availableSet.contains(l.id))
        .toList();

    // 1. Ultra-wide via active logical camera zoom (< 1.0, e.g. 0.5x or 0.6x)
    if (minZoom < 0.95) {
      hasUltraWide = true;
      final ultraLabel = formatZoomLabel(minZoom.clamp(0.4, 0.9));
      presets.add(
        CameraLensPreset(
          label: ultraLabel,
          zoomLevel: minZoom,
          cameraId: activeCameraId,
        ),
      );
    }

    // 2. Main 1x lens
    presets.add(
      CameraLensPreset(
        label: '1x',
        zoomLevel: 1.0.clamp(minZoom, maxZoom),
        cameraId: activeCameraId,
      ),
    );

    // 3. Separate physical rear cameras (ultra-wide & optical tele) if exposed
    if (openableLenses.length > 1) {
      // Find active/main reference lens
      NativeCameraLensInfo? mainLens;
      for (final l in openableLenses) {
        if (l.id == activeCameraId) {
          mainLens = l;
          break;
        }
      }
      mainLens ??= openableLenses.first;

      double metric(NativeCameraLensInfo l) =>
          l.equiv35mm > 5.0 ? l.equiv35mm : l.focalLength;

      final refMetric = metric(mainLens);

      if (refMetric > 0.0) {
        // Ultra-wide physical lens (smaller focal length than main)
        if (!hasUltraWide) {
          final ultraCandidates = openableLenses
              .where(
                (l) =>
                    l.id != activeCameraId &&
                    metric(l) > 0.0 &&
                    metric(l) < refMetric * 0.80,
              )
              .toList()
            ..sort((a, b) => metric(a).compareTo(metric(b)));

          if (ultraCandidates.isNotEmpty) {
            final u = ultraCandidates.first;
            final ratio = ((metric(u) / refMetric) * 10).round() / 10;
            final label = '${ratio.clamp(0.5, 0.8).toStringAsFixed(1)}x';
            presets.insert(
              0,
              CameraLensPreset(
                label: label,
                zoomLevel: 1.0,
                cameraId: u.id,
              ),
            );
            hasUltraWide = true;
          }
        }

        // Optical telephoto physical lens (larger focal length than main)
        final teleCandidates = openableLenses
            .where(
              (l) =>
                  l.id != activeCameraId &&
                  metric(l) > refMetric * 1.65,
            )
            .toList()
          ..sort((a, b) => metric(a).compareTo(metric(b)));

        if (teleCandidates.isNotEmpty) {
          final t = teleCandidates.first;
          final ratio = metric(t) / refMetric;
          final label = formatZoomLabel(ratio);
          presets.add(
            CameraLensPreset(
              label: label,
              zoomLevel: 1.0,
              cameraId: t.id,
            ),
          );
          hasOpticalTele = true;
        }
      }
    }

    // 4. Add a single clean 2x tele button if supported and no optical tele was added
    if (!hasOpticalTele && maxZoom >= 1.95) {
      if (!presets.any((p) => p.label == '2x')) {
        presets.add(
          CameraLensPreset(
            label: '2x',
            zoomLevel: 2.0.clamp(minZoom, maxZoom),
            cameraId: activeCameraId,
          ),
        );
      }
    }

    // Sort from widest (0.6x) -> main (1x) -> tele (2x)
    double parseRatio(String label) =>
        double.tryParse(label.replaceAll('x', '')) ?? 1.0;
    presets.sort((a, b) => parseRatio(a.label).compareTo(parseRatio(b.label)));

    return presets;
  }
}
