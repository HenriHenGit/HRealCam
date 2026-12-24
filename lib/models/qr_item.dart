import 'package:intl/intl.dart';

class QrFormula {
  /// Formula: barcode + OFE + yyyyMMdd(receiveDate + 2 days) + D20
  static DateTime computeTargetDate(DateTime receiveDate) {
    final normalized = DateTime(
      receiveDate.year,
      receiveDate.month,
      receiveDate.day,
    );
    return normalized.add(const Duration(days: 2));
  }

  static String buildSuffix(DateTime receiveDate) {
    final target = computeTargetDate(receiveDate);
    final datePart = DateFormat('yyyyMMdd').format(target);
    return 'OFE${datePart}D20';
  }

  static String buildQrData({
    required String barcode,
    required DateTime receiveDate,
  }) {
    final cleanBarcode = barcode.trim();
    return '$cleanBarcode${buildSuffix(receiveDate)}';
  }

  /// Parses one or more barcodes from pasted/OCR text (separated by newlines,
  /// commas, semicolons, or whitespace). Preserves order and removes duplicates.
  static List<String> parseBarcodesFromText(String rawText) {
    final tokens = rawText.split(RegExp(r'[\r\n,;\t\s]+'));
    final result = <String>[];
    final seen = <String>{};
    for (final token in tokens) {
      final cleaned = token.trim();
      if (cleaned.isNotEmpty && seen.add(cleaned)) {
        result.add(cleaned);
      }
    }
    return result;
  }
}

class QrItem {
  final String id;
  final String barcode;

  const QrItem({
    required this.id,
    required this.barcode,
  });

  String qrData(DateTime receiveDate) => QrFormula.buildQrData(
        barcode: barcode,
        receiveDate: receiveDate,
      );
}
