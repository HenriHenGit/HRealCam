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
}
