import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/widgets.dart' as pw;

import '../theme/app_theme.dart';

/// Renders a crisp vector Code 128 barcode (with QR fallback for non-ASCII data)
/// directly on a Flutter Canvas, matching the exact barcode generated in PDF exports.
class GeneratedBarcodeView extends StatelessWidget {
  final String data;
  final double height;
  final double? width;
  final bool showText;
  final double textFontSize;
  final EdgeInsetsGeometry padding;

  const GeneratedBarcodeView({
    super.key,
    required this.data,
    this.height = 54,
    this.width,
    this.showText = true,
    this.textFontSize = 12,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
  });

  static bool isAsciiCode(String code) =>
      code.isNotEmpty && code.codeUnits.every((c) => c >= 32 && c <= 126);

  @override
  Widget build(BuildContext context) {
    final trimmed = data.trim();
    final isAscii = isAsciiCode(trimmed);

    return Container(
      width: width,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE0E6EE)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: isAscii ? (width ?? double.infinity) : height,
            height: height,
            child: trimmed.isEmpty
                ? const Center(
                    child: Text(
                      'Mã trống',
                      style: TextStyle(color: Colors.black45, fontSize: 12),
                    ),
                  )
                : CustomPaint(
                    painter: _VectorBarcodePainter(
                      data: trimmed,
                      barcode: isAscii
                          ? pw.Barcode.code128()
                          : pw.Barcode.qrCode(),
                    ),
                  ),
          ),
          if (showText) ...[
            const SizedBox(height: 5),
            Text(
              trimmed,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'RobotoMono',
                color: Colors.black87,
                fontSize: textFontSize,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _VectorBarcodePainter extends CustomPainter {
  final String data;
  final pw.Barcode barcode;

  const _VectorBarcodePainter({
    required this.data,
    required this.barcode,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0 || data.isEmpty) return;

    try {
      final elements = barcode.make(
        data,
        width: size.width,
        height: size.height,
        drawText: false,
      );

      final blackPaint = Paint()
        ..color = Colors.black
        ..style = PaintingStyle.fill
        ..isAntiAlias = false;

      for (final elem in elements) {
        if (elem is pw.BarcodeBar && elem.black) {
          canvas.drawRect(
            Rect.fromLTWH(elem.left, elem.top, elem.width, elem.height),
            blackPaint,
          );
        }
      }
    } catch (_) {
      final tp = TextPainter(
        text: const TextSpan(
          text: 'Không thể tạo mã vạch',
          style: TextStyle(color: Colors.black54, fontSize: 11),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width);
      tp.paint(
        canvas,
        Offset(
          (size.width - tp.width) / 2,
          (size.height - tp.height) / 2,
        ),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _VectorBarcodePainter oldDelegate) =>
      oldDelegate.data != data ||
      oldDelegate.barcode.runtimeType != barcode.runtimeType;
}

/// Full-screen review screen for viewing a generated barcode image (pinch-to-zoom)
/// and optionally switching to the captured TF product photo.
class BarcodeReviewScreen extends StatefulWidget {
  final String barcode;
  final int? quantity;
  final String? photoPath;
  final bool initialShowPhoto;

  const BarcodeReviewScreen({
    super.key,
    required this.barcode,
    this.quantity,
    this.photoPath,
    this.initialShowPhoto = false,
  });

  @override
  State<BarcodeReviewScreen> createState() => _BarcodeReviewScreenState();
}

class _BarcodeReviewScreenState extends State<BarcodeReviewScreen> {
  late bool _showPhoto;

  bool get _hasBarcode => widget.barcode.trim().isNotEmpty;

  bool get _hasPhoto =>
      widget.photoPath != null &&
      widget.photoPath!.isNotEmpty &&
      File(widget.photoPath!).existsSync();

  @override
  void initState() {
    super.initState();
    _showPhoto = (widget.initialShowPhoto || !_hasBarcode) && _hasPhoto;
  }

  @override
  Widget build(BuildContext context) {
    final isAscii = GeneratedBarcodeView.isAsciiCode(widget.barcode.trim());

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(_showPhoto ? 'Ảnh sản phẩm TF' : 'Xem mã Barcode'),
        actions: [
          if (_hasBarcode)
            IconButton(
              tooltip: 'Sao chép mã',
              icon: const Icon(Icons.copy_rounded),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: widget.barcode));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Đã sao chép: ${widget.barcode}'),
                    duration: const Duration(seconds: 1),
                  ),
                );
              },
            ),
          if (!_hasBarcode && widget.quantity != null)
            Center(
              child: Container(
                margin: const EdgeInsets.only(right: 14),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.gs25Blue.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  'X${widget.quantity}',
                  style: const TextStyle(
                    color: Color(0xFFFFF5B8),
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          if (_hasPhoto && _hasBarcode)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFF142132),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _ModeTabButton(
                        icon: Icons.view_week_rounded,
                        label: 'Barcode đã tạo',
                        selected: !_showPhoto,
                        onTap: () => setState(() => _showPhoto = false),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _ModeTabButton(
                        icon: Icons.photo_camera_back_rounded,
                        label: 'Ảnh sản phẩm TF',
                        selected: _showPhoto,
                        onTap: () => setState(() => _showPhoto = true),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: Center(
              child: InteractiveViewer(
                minScale: 0.7,
                maxScale: 4.5,
                child: _showPhoto && _hasPhoto
                    ? Padding(
                        padding: const EdgeInsets.all(12),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.file(
                            File(widget.photoPath!),
                            fit: BoxFit.contain,
                          ),
                        ),
                      )
                    : Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: double.infinity,
                              constraints: const BoxConstraints(maxWidth: 420),
                              padding: const EdgeInsets.fromLTRB(20, 26, 20, 22),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(18),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppTheme.gs25SkyBlue
                                        .withValues(alpha: 0.25),
                                    blurRadius: 24,
                                  ),
                                ],
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  GeneratedBarcodeView(
                                    data: widget.barcode,
                                    height: isAscii ? 130 : 220,
                                    showText: true,
                                    textFontSize: 18,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 8,
                                    ),
                                  ),
                                  if (widget.quantity != null) ...[
                                    const SizedBox(height: 14),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF101C2C),
                                        borderRadius: BorderRadius.circular(24),
                                      ),
                                      child: Text(
                                        'Số lượng TF: X${widget.quantity}',
                                        style: const TextStyle(
                                          color: Color(0xFFFFF5B8),
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'Chụm hai ngón tay để phóng to / thu nhỏ',
                              style: TextStyle(
                                color: Colors.white54,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeTabButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTabButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? AppTheme.gs25Blue : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? Colors.white : Colors.white60,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : Colors.white70,
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
