import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/qr_item.dart';

class QrPdfService {
  static Future<Uint8List> buildPdf({
    required List<QrItem> items,
    required DateTime receiveDate,
  }) async {
    final fontData = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
    final ttf = pw.Font.ttf(fontData);

    final doc = pw.Document(
      theme: pw.ThemeData.withFont(
        base: ttf,
        bold: ttf,
      ),
    );

    final receiveDateStr = DateFormat('dd/MM/yyyy').format(receiveDate);
    final suffix = QrFormula.buildSuffix(receiveDate);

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
                  'DANH SÁCH MÃ QR',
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
              'Ngày nhận hàng: $receiveDateStr   |   Hậu tố: $suffix   |   Tổng: ${items.length} mã',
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
          // 2-column grid of crisp vector QR cards
          const int columns = 2;
          final rows = <pw.Widget>[];

          for (int i = 0; i < items.length; i += columns) {
            final rowChildren = <pw.Widget>[];
            for (int j = 0; j < columns; j++) {
              final idx = i + j;
              if (idx < items.length) {
                final item = items[idx];
                final fullQr = item.qrData(receiveDate);
                rowChildren.add(
                  pw.Expanded(
                    child: pw.Container(
                      margin: const pw.EdgeInsets.all(6),
                      padding: const pw.EdgeInsets.all(12),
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
                          pw.Text(
                            '#${idx + 1}  •  ${item.barcode}',
                            style: pw.TextStyle(
                              font: ttf,
                              fontSize: 11,
                              fontWeight: pw.FontWeight.bold,
                            ),
                            textAlign: pw.TextAlign.center,
                          ),
                          pw.SizedBox(height: 8),
                          pw.BarcodeWidget(
                            barcode: pw.Barcode.qrCode(
                              errorCorrectLevel:
                                  pw.BarcodeQRCorrectionLevel.medium,
                            ),
                            data: fullQr,
                            width: 125,
                            height: 125,
                          ),
                          pw.SizedBox(height: 8),
                          pw.Text(
                            fullQr,
                            style: pw.TextStyle(
                              font: ttf,
                              fontSize: 9.5,
                              color: PdfColors.grey800,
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

  static Future<void> previewAndPrint({
    required List<QrItem> items,
    required DateTime receiveDate,
  }) async {
    final suffix = QrFormula.buildSuffix(receiveDate);
    final bytes = await buildPdf(items: items, receiveDate: receiveDate);
    await Printing.layoutPdf(
      name: 'QR_$suffix.pdf',
      onLayout: (_) async => bytes,
    );
  }

  static Future<void> sharePdf({
    required List<QrItem> items,
    required DateTime receiveDate,
  }) async {
    final suffix = QrFormula.buildSuffix(receiveDate);
    final bytes = await buildPdf(items: items, receiveDate: receiveDate);
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'QR_$suffix.pdf',
    );
  }
}
