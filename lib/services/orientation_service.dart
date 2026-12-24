import 'dart:io';

import 'package:flutter/services.dart';

/// Streams the physical device orientation directly from Android's hardware
/// OrientationEventListener (works even when the UI is locked to portrait or
/// system Auto-Rotate is disabled).
class OrientationService {
  static const EventChannel _channel =
      EventChannel('com.timestampcam.hrealcam/orientation');

  static Stream<DeviceOrientation> get orientationStream {
    if (!Platform.isAndroid) {
      return Stream<DeviceOrientation>.value(DeviceOrientation.portraitUp);
    }

    return _channel.receiveBroadcastStream().map((event) {
      final deg = (event is int) ? event : 0;
      switch (deg) {
        case 270:
          // Phone rotated 90° CCW (top edge points left)
          return DeviceOrientation.landscapeLeft;
        case 90:
          // Phone rotated 90° CW (top edge points right)
          return DeviceOrientation.landscapeRight;
        case 180:
          return DeviceOrientation.portraitDown;
        case 0:
        default:
          return DeviceOrientation.portraitUp;
      }
    });
  }
}
