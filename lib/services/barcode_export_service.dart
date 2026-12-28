import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../models/tf_product_item.dart';

class BarcodeExportService {
  static String _escapeXml(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  /// Builds a clean, standards-compliant .xlsx Excel file with one scanned
  /// barcode per row in Column A (stored as Text so 13+ digit barcodes never
  /// turn into scientific notation or lose leading zeros).
  static Uint8List buildXlsxBytes(List<String> barcodes) {
    final rowsXml = StringBuffer();
    for (int i = 0; i < barcodes.length; i++) {
      final rowNum = i + 1;
      final escaped = _escapeXml(barcodes[i]);
      rowsXml.write(
        '<row r="$rowNum">'
        '<c r="A$rowNum" t="inlineStr"><is><t>$escaped</t></is></c>'
        '</row>',
      );
    }

    const contentTypes =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '</Types>';

    const rootRels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>';

    const workbook =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="Barcodes" sheetId="1" r:id="rId1"/></sheets>'
        '</workbook>';

    const workbookRels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '</Relationships>';

    final sheet1 =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<cols><col min="1" max="1" width="26" customWidth="1"/></cols>'
        '<sheetData>${rowsXml.toString()}</sheetData>'
        '</worksheet>';

    final archive = Archive();
    void addXml(String path, String xml) {
      final bytes = utf8.encode(xml);
      archive.addFile(ArchiveFile(path, bytes.length, bytes));
    }

    addXml('[Content_Types].xml', contentTypes);
    addXml('_rels/.rels', rootRels);
    addXml('xl/workbook.xml', workbook);
    addXml('xl/_rels/workbook.xml.rels', workbookRels);
    addXml('xl/worksheets/sheet1.xml', sheet1);

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  static Future<void> exportExcel(List<String> barcodes) async {
    final bytes = buildXlsxBytes(barcodes);
    final dir = await getTemporaryDirectory();
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final file = File('${dir.path}/Barcodes_$stamp.xlsx');
    await file.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile(
            file.path,
            mimeType:
                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          ),
        ],
        subject: 'Danh sách Barcode ($stamp)',
      ),
    );
  }

  /// Generates an A4 PDF displaying each scanned item as a crisp vector
  /// Code 128 barcode with its barcode number printed directly underneath.
  static Future<Uint8List> buildBarcodePdfBytes(List<String> barcodes) async {
    final fontData = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
    final ttf = pw.Font.ttf(fontData);

    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: ttf, bold: ttf),
    );

    final nowStr = DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now());

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        header: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'DANH SÁCH MÃ BARCODE',
                  style: pw.TextStyle(
                    font: ttf,
                    fontSize: 15,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  'Trang ${context.pageNumber}/${context.pagesCount}',
                  style: pw.TextStyle(font: ttf, fontSize: 10),
                ),
              ],
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              'Ngày xuất: $nowStr   |   Tổng cộng: ${barcodes.length} mã',
              style: pw.TextStyle(
                font: ttf,
                fontSize: 10,
                color: PdfColors.grey700,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Divider(thickness: 0.8, color: PdfColors.grey400),
            pw.SizedBox(height: 8),
          ],
        ),
        build: (context) {
          const int columns = 2;
          final rows = <pw.Widget>[];

          for (int i = 0; i < barcodes.length; i += columns) {
            final rowChildren = <pw.Widget>[];
            for (int j = 0; j < columns; j++) {
              final idx = i + j;
              if (idx < barcodes.length) {
                final code = barcodes[idx];
                final isAscii = code.codeUnits.every((c) => c >= 32 && c <= 126);

                rowChildren.add(
                  pw.Expanded(
                    child: pw.Container(
                      margin: const pw.EdgeInsets.all(6),
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(
                          color: PdfColors.grey400,
                          width: 0.8,
                        ),
                        borderRadius: pw.BorderRadius.circular(6),
                      ),
                      child: pw.Column(
                        mainAxisSize: pw.MainAxisSize.min,
                        crossAxisAlignment: pw.CrossAxisAlignment.center,
                        children: [
                          pw.BarcodeWidget(
                            barcode: isAscii
                                ? pw.Barcode.code128()
                                : pw.Barcode.qrCode(),
                            data: code,
                            width: isAscii ? 210 : 90,
                            height: isAscii ? 56 : 90,
                            drawText: false,
                          ),
                          pw.SizedBox(height: 6),
                          pw.Text(
                            code,
                            style: pw.TextStyle(
                              font: ttf,
                              fontSize: 11,
                              fontWeight: pw.FontWeight.bold,
                            ),
                            textAlign: pw.TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              } else {
                rowChildren.add(pw.Expanded(child: pw.SizedBox()));
              }
            }
            rows.add(
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: rowChildren,
              ),
            );
          }

          return rows;
        },
      ),
    );

    return doc.save();
  }

  static Future<void> previewAndPrintPdf(List<String> barcodes) async {
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final bytes = await buildBarcodePdfBytes(barcodes);
    await Printing.layoutPdf(
      name: 'Barcodes_$stamp.pdf',
      onLayout: (_) async => bytes,
    );
  }

  static Future<void> sharePdf(List<String> barcodes) async {
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final bytes = await buildBarcodePdfBytes(barcodes);
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'Barcodes_$stamp.pdf',
    );
  }

  /// Builds a standards-compliant .xlsx Excel file for TF products:
  /// - Column A: Product barcode (stored as Text to preserve leading zeros)
  /// - Column B: TF quantity (numeric)
  static Uint8List buildTfXlsxBytes(List<TfProductItem> items) {
    final rowsXml = StringBuffer();
    for (int i = 0; i < items.length; i++) {
      final rowNum = i + 1;
      final label = items[i].hasBarcode ? items[i].barcode : 'Không có mã';
      final escapedCode = _escapeXml(label);
      final qty = items[i].quantity;
      rowsXml.write(
        '<row r="$rowNum">'
        '<c r="A$rowNum" t="inlineStr"><is><t>$escapedCode</t></is></c>'
        '<c r="B$rowNum"><v>$qty</v></c>'
        '</row>',
      );
    }

    const contentTypes =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '</Types>';

    const rootRels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>';

    const workbook =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="TF_Products" sheetId="1" r:id="rId1"/></sheets>'
        '</workbook>';

    const workbookRels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '</Relationships>';

    final sheet1 =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<cols>'
        '<col min="1" max="1" width="26" customWidth="1"/>'
        '<col min="2" max="2" width="14" customWidth="1"/>'
        '</cols>'
        '<sheetData>${rowsXml.toString()}</sheetData>'
        '</worksheet>';

    final archive = Archive();
    void addXml(String path, String xml) {
      final bytes = utf8.encode(xml);
      archive.addFile(ArchiveFile(path, bytes.length, bytes));
    }

    addXml('[Content_Types].xml', contentTypes);
    addXml('_rels/.rels', rootRels);
    addXml('xl/workbook.xml', workbook);
    addXml('xl/_rels/workbook.xml.rels', workbookRels);
    addXml('xl/worksheets/sheet1.xml', sheet1);

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  static Future<void> exportTfExcel(List<TfProductItem> items) async {
    final bytes = buildTfXlsxBytes(items);
    final dir = await getTemporaryDirectory();
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final file = File('${dir.path}/TF_Products_$stamp.xlsx');
    await file.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile(
            file.path,
            mimeType:
                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          ),
        ],
        subject: 'Danh sách TF Sản phẩm ($stamp)',
      ),
    );
  }

  /// Generates an A4 PDF for TF products showing each product's captured photo
  /// on top, followed by the generated Code 128 barcode + code text and its TF quantity.
  static Future<Uint8List> buildTfPdfBytes(List<TfProductItem> items) async {
    final fontData = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
    final ttf = pw.Font.ttf(fontData);

    // Preload product photos safely
    final photoImages = <pw.MemoryImage?>[];
    for (final item in items) {
      pw.MemoryImage? memImg;
      final path = item.displayPhotoPath;
      if (path != null && path.isNotEmpty) {
        try {
          final file = File(path);
          if (await file.exists()) {
            final bytes = await file.readAsBytes();
            if (bytes.isNotEmpty) {
              memImg = pw.MemoryImage(bytes);
            }
          }
        } catch (_) {}
      }
      photoImages.add(memImg);
    }

    final totalQty = items.fold<int>(0, (sum, e) => sum + e.quantity);
    final nowStr = DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now());

    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: ttf, bold: ttf),
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(22),
        header: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'DANH SÁCH TF SẢN PHẨM',
                  style: pw.TextStyle(
                    font: ttf,
                    fontSize: 15,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  'Trang ${context.pageNumber}/${context.pagesCount}',
                  style: pw.TextStyle(font: ttf, fontSize: 10),
                ),
              ],
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              'Ngày xuất: $nowStr   |   Tổng mã: ${items.length}   |   Tổng SL TF: $totalQty',
              style: pw.TextStyle(
                font: ttf,
                fontSize: 10,
                color: PdfColors.grey700,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Divider(thickness: 0.8, color: PdfColors.grey400),
            pw.SizedBox(height: 8),
          ],
        ),
        build: (context) {
          const int columns = 2;
          final rows = <pw.Widget>[];

          for (int i = 0; i < items.length; i += columns) {
            final rowChildren = <pw.Widget>[];
            for (int j = 0; j < columns; j++) {
              final idx = i + j;
              if (idx < items.length) {
                final item = items[idx];
                final code = item.barcode.trim();
                final hasBarcode = code.isNotEmpty;
                final photo = photoImages[idx];
                final isAscii = hasBarcode &&
                    code.codeUnits.every((c) => c >= 32 && c <= 126);

                rowChildren.add(
                  pw.Expanded(
                    child: pw.Container(
                      margin: const pw.EdgeInsets.all(5),
                      padding: const pw.EdgeInsets.all(10),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(
                          color: PdfColors.grey400,
                          width: 0.8,
                        ),
                        borderRadius: pw.BorderRadius.circular(6),
                      ),
                      child: pw.Column(
                        mainAxisSize: pw.MainAxisSize.min,
                        crossAxisAlignment: pw.CrossAxisAlignment.center,
                        children: [
                          // Product photo on top
                          pw.Container(
                            width: double.infinity,
                            height: 175,
                            decoration: pw.BoxDecoration(
                              color: PdfColors.grey100,
                              borderRadius: pw.BorderRadius.circular(4),
                              border: pw.Border.all(
                                color: PdfColors.grey300,
                                width: 0.6,
                              ),
                            ),
                            alignment: pw.Alignment.center,
                            child: photo != null
                                ? pw.Image(photo, fit: pw.BoxFit.contain)
                                : pw.Text(
                                    'Không có ảnh sản phẩm',
                                    style: pw.TextStyle(
                                      font: ttf,
                                      fontSize: 9.5,
                                      color: PdfColors.grey600,
                                    ),
                                  ),
                          ),
                          pw.SizedBox(height: 8),

                          // Generated barcode underneath photo (or label when no barcode)
                          if (hasBarcode) ...[
                            pw.BarcodeWidget(
                              barcode: isAscii
                                  ? pw.Barcode.code128()
                                  : pw.Barcode.qrCode(),
                              data: code,
                              width: isAscii ? 205 : 70,
                              height: isAscii ? 46 : 70,
                              drawText: false,
                            ),
                            pw.SizedBox(height: 5),
                            pw.Text(
                              code,
                              style: pw.TextStyle(
                                font: ttf,
                                fontSize: 10.5,
                                fontWeight: pw.FontWeight.bold,
                              ),
                              textAlign: pw.TextAlign.center,
                            ),
                          ] else
                            pw.Container(
                              width: double.infinity,
                              padding: const pw.EdgeInsets.symmetric(
                                vertical: 14,
                                horizontal: 8,
                              ),
                              decoration: pw.BoxDecoration(
                                color: PdfColors.grey100,
                                borderRadius: pw.BorderRadius.circular(4),
                              ),
                              alignment: pw.Alignment.center,
                              child: pw.Text(
                                'Sản phẩm không có mã barcode',
                                style: pw.TextStyle(
                                  font: ttf,
                                  fontSize: 9.5,
                                  color: PdfColors.grey700,
                                ),
                                textAlign: pw.TextAlign.center,
                              ),
                            ),
                          pw.SizedBox(height: 6),

                          // Quantity badge
                          pw.Container(
                            padding: const pw.EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: pw.BoxDecoration(
                              color: PdfColors.blue50,
                              borderRadius: pw.BorderRadius.circular(12),
                              border: pw.Border.all(
                                color: PdfColors.blue300,
                                width: 0.7,
                              ),
                            ),
                            child: pw.Text(
                              'Số lượng TF: X${item.quantity}',
                              style: pw.TextStyle(
                                font: ttf,
                                fontSize: 10.5,
                                fontWeight: pw.FontWeight.bold,
                                color: PdfColors.blue900,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              } else {
                rowChildren.add(pw.Expanded(child: pw.SizedBox()));
              }
            }
            rows.add(
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: rowChildren,
              ),
            );
          }

          return rows;
        },
      ),
    );

    return doc.save();
  }

  static Future<void> previewAndPrintTfPdf(List<TfProductItem> items) async {
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final bytes = await buildTfPdfBytes(items);
    await Printing.layoutPdf(
      name: 'TF_Products_$stamp.pdf',
      onLayout: (_) async => bytes,
    );
  }

  static Future<void> shareTfPdf(List<TfProductItem> items) async {
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final bytes = await buildTfPdfBytes(items);
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'TF_Products_$stamp.pdf',
    );
  }
}
