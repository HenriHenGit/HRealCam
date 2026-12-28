import 'dart:convert';

import 'package:flutter/services.dart';

class TfProductItem {
  final String id;
  final String barcode;
  final int quantity;
  final String? rawPhotoPath;
  final String? watermarkedPhotoPath;
  final List<String> watermarkLines;
  final DateTime scannedAt;
  final int orientationIndex;

  const TfProductItem({
    required this.id,
    required this.barcode,
    required this.quantity,
    this.rawPhotoPath,
    this.watermarkedPhotoPath,
    this.watermarkLines = const [],
    required this.scannedAt,
    this.orientationIndex = 0,
  });

  bool get hasBarcode => barcode.trim().isNotEmpty;

  DeviceOrientation get deviceOrientation {
    final safeIdx = orientationIndex.clamp(
      0,
      DeviceOrientation.values.length - 1,
    );
    return DeviceOrientation.values[safeIdx];
  }

  String? get displayPhotoPath {
    if (watermarkedPhotoPath != null && watermarkedPhotoPath!.isNotEmpty) {
      return watermarkedPhotoPath;
    }
    if (rawPhotoPath != null && rawPhotoPath!.isNotEmpty) {
      return rawPhotoPath;
    }
    return null;
  }

  TfProductItem copyWith({
    String? id,
    String? barcode,
    int? quantity,
    String? rawPhotoPath,
    String? watermarkedPhotoPath,
    List<String>? watermarkLines,
    DateTime? scannedAt,
    int? orientationIndex,
  }) {
    return TfProductItem(
      id: id ?? this.id,
      barcode: barcode ?? this.barcode,
      quantity: quantity ?? this.quantity,
      rawPhotoPath: rawPhotoPath ?? this.rawPhotoPath,
      watermarkedPhotoPath: watermarkedPhotoPath ?? this.watermarkedPhotoPath,
      watermarkLines: watermarkLines ?? this.watermarkLines,
      scannedAt: scannedAt ?? this.scannedAt,
      orientationIndex: orientationIndex ?? this.orientationIndex,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'barcode': barcode,
      'quantity': quantity,
      'rawPhotoPath': rawPhotoPath,
      'watermarkedPhotoPath': watermarkedPhotoPath,
      'watermarkLines': watermarkLines,
      'scannedAt': scannedAt.toIso8601String(),
      'orientationIndex': orientationIndex,
    };
  }

  factory TfProductItem.fromMap(Map<String, dynamic> map) {
    final rawLines = map['watermarkLines'];
    final lines = rawLines is List
        ? rawLines.map((e) => e.toString()).toList()
        : const <String>[];
    final parsedQty = (map['quantity'] as num?)?.toInt() ?? 1;

    return TfProductItem(
      id: (map['id'] as String?) ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      barcode: (map['barcode'] as String?) ?? '',
      quantity: parsedQty < 1 ? 1 : parsedQty,
      rawPhotoPath: map['rawPhotoPath'] as String?,
      watermarkedPhotoPath: map['watermarkedPhotoPath'] as String?,
      watermarkLines: lines,
      scannedAt: map['scannedAt'] != null
          ? (DateTime.tryParse(map['scannedAt'] as String) ?? DateTime.now())
          : DateTime.now(),
      orientationIndex: (map['orientationIndex'] as num?)?.toInt() ?? 0,
    );
  }

  String toJson() => jsonEncode(toMap());

  factory TfProductItem.fromJson(String source) =>
      TfProductItem.fromMap(jsonDecode(source) as Map<String, dynamic>);
}
