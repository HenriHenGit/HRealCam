import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timestamp_camera_app/models/qr_item.dart';
import 'package:timestamp_camera_app/models/tf_product_item.dart';
import 'package:timestamp_camera_app/models/watermark_config.dart';
import 'package:timestamp_camera_app/services/barcode_export_service.dart';
import 'package:timestamp_camera_app/services/camera_lens_service.dart';
import 'package:timestamp_camera_app/services/location_service.dart';

void main() {
  test('BarcodeExportService builds valid XLSX with exact scanned barcodes', () {
    final codes = ['2701033000138', '2701030000647', '0012345'];
    final bytes = BarcodeExportService.buildXlsxBytes(codes);
    final archive = ZipDecoder().decodeBytes(bytes);

    final sheetFile = archive.findFile('xl/worksheets/sheet1.xml');
    expect(sheetFile, isNotNull);
    final xml = utf8.decode(sheetFile!.content as List<int>);
    expect(xml, contains('<c r="A1" t="inlineStr"><is><t>2701033000138</t></is></c>'));
    expect(xml, contains('<c r="A2" t="inlineStr"><is><t>2701030000647</t></is></c>'));
    expect(xml, contains('<c r="A3" t="inlineStr"><is><t>0012345</t></is></c>'));
  });

  test('QrFormula generates barcode + OFE + yyyyMMdd(+2) + D20', () {
    final receiveDate = DateTime(2026, 12, 7);
    expect(
      QrFormula.buildQrData(barcode: 'ABC123456', receiveDate: receiveDate),
      'ABC123456OFE20261209D20',
    );

    final yearEnd = DateTime(2026, 12, 30);
    expect(
      QrFormula.buildQrData(barcode: '998877', receiveDate: yearEnd),
      '998877OFE20270101D20',
    );

    expect(
      QrFormula.parseBarcodesFromText('111\n222, 333  111\r\n444'),
      ['111', '222', '333', '444'],
    );
  });

  test('WatermarkConfig formats 4 Vietnamese rows at bottomRight with SVN-Arial', () {
    final fixedNow = DateTime(2026, 12, 8, 2, 33, 47);
    const config = WatermarkConfig();

    expect(config.position, WatermarkPosition.bottomRight);
    expect(config.font, WatermarkFont.svnArial);
    expect(config.backgroundOpacity, 0.0);

    final autoLines = config.buildLines(
      now: fixedNow,
      autoAddress: LocationResult.normalizeStreet('1078 Đ. Lê Văn Lương, Nhà Bè'),
      autoArea: LocationResult.deriveFullArea('Hồ Chí Minh'),
      autoCity: LocationResult.deriveShortCity('Thành phố Hồ Chí Minh'),
    );

    expect(autoLines, [
      '8 thg 12, 2026 02:33:47',
      '1078 Đường Lê Văn Lương',
      'Thành phố Hồ Chí Minh',
      'Hồ Chí Minh',
    ]);
  });

  test('CameraLensService builds clean stock-like ultra-wide, 1x, and tele presets', () {
    // Case 1: Logical multi-camera exposing 0.6x..10x zoom range -> clean 0.6x, 1x, 2x
    final logicalPresets = CameraLensService.buildRearPresets(
      activeCameraId: '0',
      minZoom: 0.6,
      maxZoom: 10.0,
      availableBackIds: const ['0'],
      nativeBackLenses: const [],
    );
    expect(
      logicalPresets.map((p) => p.label).toList(),
      ['0.6x', '1x', '2x'],
    );

    // Case 2: Separate physical rear lenses (even when equiv35mm is 0, falls back to focalLength)
    final physicalPresets = CameraLensService.buildRearPresets(
      activeCameraId: '0',
      minZoom: 1.0,
      maxZoom: 8.0,
      availableBackIds: const ['0', '2', '3'],
      nativeBackLenses: const [
        NativeCameraLensInfo(
          id: '0',
          focalLength: 5.4,
          equiv35mm: 0.0,
          minZoom: 1.0,
          maxZoom: 8.0,
        ),
        NativeCameraLensInfo(
          id: '2',
          focalLength: 2.2,
          equiv35mm: 0.0,
          minZoom: 1.0,
          maxZoom: 2.0,
        ),
        NativeCameraLensInfo(
          id: '3',
          focalLength: 10.8,
          equiv35mm: 0.0,
          minZoom: 1.0,
          maxZoom: 5.0,
        ),
      ],
    );
    expect(
      physicalPresets.map((p) => p.label).toList(),
      ['0.5x', '1x', '2x'],
    );
    expect(physicalPresets.first.cameraId, '2');
    expect(physicalPresets.last.cameraId, '3');
  });

  test('BarcodeExportService builds valid 2-column TF XLSX (barcode + quantity)', () {
    final items = [
      TfProductItem(
        id: '1',
        barcode: '0089345678901',
        quantity: 5,
        scannedAt: DateTime(2026, 12, 29, 1, 0),
      ),
      TfProductItem(
        id: '2',
        barcode: '2701033000138',
        quantity: 12,
        scannedAt: DateTime(2026, 12, 29, 1, 5),
      ),
      TfProductItem(
        id: '3',
        barcode: '',
        quantity: 3,
        scannedAt: DateTime(2026, 12, 29, 1, 10),
      ),
    ];

    final bytes = BarcodeExportService.buildTfXlsxBytes(items);
    final archive = ZipDecoder().decodeBytes(bytes);

    final sheetFile = archive.findFile('xl/worksheets/sheet1.xml');
    expect(sheetFile, isNotNull);
    final xml = utf8.decode(sheetFile!.content as List<int>);
    expect(
      xml,
      contains('<c r="A1" t="inlineStr"><is><t>0089345678901</t></is></c><c r="B1"><v>5</v></c>'),
    );
    expect(
      xml,
      contains('<c r="A2" t="inlineStr"><is><t>2701033000138</t></is></c><c r="B2"><v>12</v></c>'),
    );
    expect(
      xml,
      contains('<c r="A3" t="inlineStr"><is><t>Không có mã</t></is></c><c r="B3"><v>3</v></c>'),
    );
    expect(items.last.hasBarcode, isFalse);

    final decoded = TfProductItem.fromJson(items.first.toJson());
    expect(decoded.barcode, '0089345678901');
    expect(decoded.quantity, 5);
  });
}
