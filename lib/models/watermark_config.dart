import 'dart:convert';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

enum WatermarkPosition { topLeft, topRight, bottomLeft, bottomRight }

extension WatermarkPositionExt on WatermarkPosition {
  String get label {
    switch (this) {
      case WatermarkPosition.topLeft:
        return 'Trên - Trái';
      case WatermarkPosition.topRight:
        return 'Trên - Phải';
      case WatermarkPosition.bottomLeft:
        return 'Dưới - Trái';
      case WatermarkPosition.bottomRight:
        return 'Dưới - Phải';
    }
  }

  Alignment get alignment {
    switch (this) {
      case WatermarkPosition.topLeft:
        return Alignment.topLeft;
      case WatermarkPosition.topRight:
        return Alignment.topRight;
      case WatermarkPosition.bottomLeft:
        return Alignment.bottomLeft;
      case WatermarkPosition.bottomRight:
        return Alignment.bottomRight;
    }
  }

  TextAlign get textAlign {
    switch (this) {
      case WatermarkPosition.topLeft:
      case WatermarkPosition.bottomLeft:
        return TextAlign.left;
      case WatermarkPosition.topRight:
      case WatermarkPosition.bottomRight:
        return TextAlign.right;
    }
  }
}

enum WatermarkFont { svnArial, svnSegoeUI, svnSegoeUICondensed, svnTitillium }

extension WatermarkFontExt on WatermarkFont {
  String get fontFamily {
    switch (this) {
      case WatermarkFont.svnArial:
        return 'SVNArial';
      case WatermarkFont.svnSegoeUI:
        return 'SVNSegoeUI';
      case WatermarkFont.svnSegoeUICondensed:
        return 'SVNSegoeUICondensed';
      case WatermarkFont.svnTitillium:
        return 'SVNTitillium';
    }
  }

  String get label {
    switch (this) {
      case WatermarkFont.svnArial:
        return 'SVN-Arial (Chuẩn gốc)';
      case WatermarkFont.svnSegoeUI:
        return 'SVN-Segoe UI';
      case WatermarkFont.svnSegoeUICondensed:
        return 'SVN-Segoe Condensed';
      case WatermarkFont.svnTitillium:
        return 'SVN-Titillium';
    }
  }
}

class WatermarkConfig {
  final bool showDateTime;
  final bool useCustomDateTime;
  final DateTime? customDateTime;
  final String dateFormat;

  /// Line 2: Street address, e.g. "9 Đoàn Văn Bơ"
  final bool showAddress;
  final bool useCustomAddress;
  final String customAddress;

  /// Line 3: Area / Full city, e.g. "Thành phố Hồ Chí Minh"
  final bool showArea;
  final bool useCustomArea;
  final String customArea;

  /// Line 4: Short city / province, e.g. "Hồ Chí Minh"
  final bool showCity;
  final bool useCustomCity;
  final String customCity;

  final bool showNote;
  final String customNote;

  final WatermarkPosition position;
  final WatermarkFont font;
  final double fontSize;
  final int textColorValue;
  final double backgroundOpacity;
  final bool showGrid;

  static const String defaultDateFormat = "d 'thg' M, yyyy HH:mm:ss";

  static const List<String> availableDateFormats = [
    "d 'thg' M, yyyy HH:mm:ss",
    "dd 'thg' MM, yyyy HH:mm:ss",
    'dd/MM/yyyy HH:mm:ss',
    'yyyy-MM-dd HH:mm:ss',
  ];

  const WatermarkConfig({
    this.showDateTime = true,
    this.useCustomDateTime = false,
    this.customDateTime,
    this.dateFormat = defaultDateFormat,
    this.showAddress = true,
    this.useCustomAddress = false,
    this.customAddress = '',
    this.showArea = true,
    this.useCustomArea = false,
    this.customArea = '',
    this.showCity = true,
    this.useCustomCity = false,
    this.customCity = '',
    this.showNote = true,
    this.customNote = '',
    this.position = WatermarkPosition.bottomRight,
    this.font = WatermarkFont.svnArial,
    this.fontSize = 16.0,
    this.textColorValue = 0xFFFFFFFF,
    this.backgroundOpacity = 0.0,
    this.showGrid = false,
  });

  Color get textColor => Color(textColorValue);

  TextStyle buildTextStyle({double scale = 1.0}) {
    return TextStyle(
      fontFamily: font.fontFamily,
      color: textColor,
      fontSize: fontSize * scale,
      fontWeight: FontWeight.w400,
      height: 1.18,
      letterSpacing: font == WatermarkFont.svnSegoeUICondensed ? 0.05 : 0.1,
      fontFeatures: const [FontFeature.tabularFigures()],
      shadows: [
        Shadow(
          color: Colors.black.withValues(alpha: 0.92),
          blurRadius: 1.4 * scale,
          offset: Offset(0.8 * scale, 0.8 * scale),
        ),
        Shadow(
          color: Colors.black.withValues(alpha: 0.45),
          blurRadius: 3.2 * scale,
          offset: Offset.zero,
        ),
      ],
    );
  }

  List<String> buildLines({
    required DateTime now,
    required String autoAddress,
    required String autoArea,
    required String autoCity,
  }) {
    final lines = <String>[];

    // Row 1: Date + "thg" + Month + ", " + Year + Time
    if (showDateTime) {
      final dt = (useCustomDateTime && customDateTime != null)
          ? customDateTime!
          : now;
      try {
        lines.add(DateFormat(dateFormat).format(dt));
      } catch (_) {
        lines.add(DateFormat(defaultDateFormat).format(dt));
      }
    }

    // Row 2: Street address (e.g. "9 Đoàn Văn Bơ")
    if (showAddress) {
      final addr = useCustomAddress ? customAddress.trim() : autoAddress.trim();
      if (addr.isNotEmpty) {
        lines.add(addr);
      }
    }

    // Row 3: Area (e.g. "Thành phố Hồ Chí Minh")
    if (showArea) {
      final area = useCustomArea ? customArea.trim() : autoArea.trim();
      if (area.isNotEmpty) {
        lines.add(area);
      }
    }

    // Row 4: Short city (e.g. "Hồ Chí Minh")
    if (showCity) {
      final city = useCustomCity ? customCity.trim() : autoCity.trim();
      if (city.isNotEmpty) {
        lines.add(city);
      }
    }

    if (showNote && customNote.trim().isNotEmpty) {
      for (final line in customNote.trim().split('\n')) {
        if (line.trim().isNotEmpty) {
          lines.add(line.trim());
        }
      }
    }

    return lines;
  }

  WatermarkConfig copyWith({
    bool? showDateTime,
    bool? useCustomDateTime,
    DateTime? customDateTime,
    String? dateFormat,
    bool? showAddress,
    bool? useCustomAddress,
    String? customAddress,
    bool? showArea,
    bool? useCustomArea,
    String? customArea,
    bool? showCity,
    bool? useCustomCity,
    String? customCity,
    bool? showNote,
    String? customNote,
    WatermarkPosition? position,
    WatermarkFont? font,
    double? fontSize,
    int? textColorValue,
    double? backgroundOpacity,
    bool? showGrid,
  }) {
    return WatermarkConfig(
      showDateTime: showDateTime ?? this.showDateTime,
      useCustomDateTime: useCustomDateTime ?? this.useCustomDateTime,
      customDateTime: customDateTime ?? this.customDateTime,
      dateFormat: dateFormat ?? this.dateFormat,
      showAddress: showAddress ?? this.showAddress,
      useCustomAddress: useCustomAddress ?? this.useCustomAddress,
      customAddress: customAddress ?? this.customAddress,
      showArea: showArea ?? this.showArea,
      useCustomArea: useCustomArea ?? this.useCustomArea,
      customArea: customArea ?? this.customArea,
      showCity: showCity ?? this.showCity,
      useCustomCity: useCustomCity ?? this.useCustomCity,
      customCity: customCity ?? this.customCity,
      showNote: showNote ?? this.showNote,
      customNote: customNote ?? this.customNote,
      position: position ?? this.position,
      font: font ?? this.font,
      fontSize: fontSize ?? this.fontSize,
      textColorValue: textColorValue ?? this.textColorValue,
      backgroundOpacity: backgroundOpacity ?? this.backgroundOpacity,
      showGrid: showGrid ?? this.showGrid,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'showDateTime': showDateTime,
      'useCustomDateTime': useCustomDateTime,
      'customDateTime': customDateTime?.toIso8601String(),
      'dateFormat': dateFormat,
      'showAddress': showAddress,
      'useCustomAddress': useCustomAddress,
      'customAddress': customAddress,
      'showArea': showArea,
      'useCustomArea': useCustomArea,
      'customArea': customArea,
      'showCity': showCity,
      'useCustomCity': useCustomCity,
      'customCity': customCity,
      'showNote': showNote,
      'customNote': customNote,
      'position': position.index,
      'font': font.index,
      'fontSize': fontSize,
      'textColorValue': textColorValue,
      'backgroundOpacity': backgroundOpacity,
      'showGrid': showGrid,
    };
  }

  factory WatermarkConfig.fromMap(Map<String, dynamic> map) {
    final posIdx =
        (map['position'] as int?) ?? WatermarkPosition.bottomRight.index;
    final safePosIdx = posIdx.clamp(0, WatermarkPosition.values.length - 1);

    final fontIdx = (map['font'] as int?) ?? WatermarkFont.svnArial.index;
    final safeFontIdx = fontIdx.clamp(0, WatermarkFont.values.length - 1);

    return WatermarkConfig(
      showDateTime: (map['showDateTime'] as bool?) ?? true,
      useCustomDateTime: (map['useCustomDateTime'] as bool?) ?? false,
      customDateTime: map['customDateTime'] != null
          ? DateTime.tryParse(map['customDateTime'] as String)
          : null,
      dateFormat: (map['dateFormat'] as String?) ?? defaultDateFormat,
      showAddress: (map['showAddress'] as bool?) ?? true,
      useCustomAddress: (map['useCustomAddress'] as bool?) ?? false,
      customAddress: (map['customAddress'] as String?) ?? '',
      showArea: (map['showArea'] as bool?) ?? true,
      useCustomArea: (map['useCustomArea'] as bool?) ?? false,
      customArea: (map['customArea'] as String?) ?? '',
      showCity: (map['showCity'] as bool?) ?? true,
      useCustomCity: (map['useCustomCity'] as bool?) ?? false,
      customCity: (map['customCity'] as String?) ?? '',
      showNote: (map['showNote'] as bool?) ?? true,
      customNote: (map['customNote'] as String?) ?? '',
      position: WatermarkPosition.values[safePosIdx],
      font: WatermarkFont.values[safeFontIdx],
      fontSize: ((map['fontSize'] as num?) ?? 13.0).toDouble(),
      textColorValue: (map['textColorValue'] as int?) ?? 0xFFFFFFFF,
      backgroundOpacity: ((map['backgroundOpacity'] as num?) ?? 0.0).toDouble(),
      showGrid: (map['showGrid'] as bool?) ?? false,
    );
  }

  String toJson() => jsonEncode(toMap());

  factory WatermarkConfig.fromJson(String source) =>
      WatermarkConfig.fromMap(jsonDecode(source) as Map<String, dynamic>);
}
