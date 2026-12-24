import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/qr_item.dart';
import '../services/qr_pdf_service.dart';
import '../theme/app_theme.dart';
import '../widgets/template_ui.dart';
import 'barcode_scan_screen.dart';
import 'photo_ocr_screen.dart';

class QrGeneratorScreen extends StatefulWidget {
  final VoidCallback? onOpenDrawer;

  const QrGeneratorScreen({super.key, this.onOpenDrawer});

  @override
  State<QrGeneratorScreen> createState() => QrGeneratorScreenState();
}

class QrGeneratorScreenState extends State<QrGeneratorScreen> {
  DateTime _receiveDate = DateTime.now();
  final List<QrItem> _items = [];
  final TextEditingController _quickInputController = TextEditingController();
  bool _exportingPdf = false;
  int _idCounter = 0;

  @override
  void dispose() {
    _quickInputController.dispose();
    super.dispose();
  }

  void _addBarcodes(List<String> barcodes) {
    if (barcodes.isEmpty) return;
    setState(() {
      for (final raw in barcodes) {
        final cleaned = raw.trim();
        if (cleaned.isNotEmpty) {
          _idCounter++;
          _items.add(QrItem(id: '$_idCounter', barcode: cleaned));
        }
      }
    });
  }

  Future<void> _pickReceiveDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _receiveDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: 'Chọn ngày nhận hàng',
    );
    if (picked != null && mounted) {
      setState(() => _receiveDate = picked);
    }
  }

  Future<void> openBarcodeScanner() async {
    final result = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute(builder: (_) => const BarcodeScanScreen()),
    );
    if (result != null && result.isNotEmpty) {
      _addBarcodes(result);
    }
  }

  Future<void> _openPhotoOcr() async {
    final result = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute(builder: (_) => const PhotoOcrScreen()),
    );
    if (result != null && result.isNotEmpty) {
      _addBarcodes(result);
    }
  }

  Future<void> _pasteAndAddQuick() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bộ nhớ tạm đang trống.')),
      );
      return;
    }
    _quickInputController.text = text;
  }

  void _addFromQuickInput() {
    final codes = QrFormula.parseBarcodesFromText(_quickInputController.text);
    if (codes.isEmpty) return;
    _addBarcodes(codes);
    _quickInputController.clear();
    FocusScope.of(context).unfocus();
  }

  Future<void> _exportPdf({required bool share}) async {
    if (_items.isEmpty || _exportingPdf) return;
    setState(() => _exportingPdf = true);
    try {
      if (share) {
        await QrPdfService.sharePdf(
          items: _items,
          receiveDate: _receiveDate,
        );
      } else {
        await QrPdfService.previewAndPrint(
          items: _items,
          receiveDate: _receiveDate,
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi xuất PDF: $e')),
      );
    } finally {
      if (mounted) setState(() => _exportingPdf = false);
    }
  }

  void _openFullScreenViewer(int initialIndex) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _FullScreenQrViewer(
          items: _items,
          receiveDate: _receiveDate,
          initialIndex: initialIndex,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final receiveDateStr = DateFormat('dd/MM/yyyy').format(_receiveDate);
    final bottomSpace = 92.0 + MediaQuery.of(context).padding.bottom;

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 12, 4),
            child: Row(
              children: [
                if (widget.onOpenDrawer != null)
                  IconButton(
                    tooltip: 'Menu',
                    onPressed: widget.onOpenDrawer,
                    icon: const Icon(Icons.menu_rounded),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Tạo mã QR',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Ngày nhận: $receiveDateStr  •  ${_items.length} mã',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_items.isNotEmpty) ...[
                  IconButton(
                    tooltip: 'Xem / In PDF',
                    onPressed:
                        _exportingPdf ? null : () => _exportPdf(share: false),
                    icon: Icon(Icons.picture_as_pdf, color: scheme.primary),
                  ),
                  IconButton(
                    tooltip: 'Chia sẻ PDF',
                    onPressed:
                        _exportingPdf ? null : () => _exportPdf(share: true),
                    icon: Icon(Icons.share, color: scheme.primary),
                  ),
                  IconButton(
                    tooltip: 'Xóa tất cả',
                    onPressed: () => setState(() => _items.clear()),
                    icon: const Icon(Icons.delete_sweep_outlined),
                  ),
                ],
              ],
            ),
          ),

          if (_exportingPdf) const LinearProgressIndicator(minHeight: 2),

          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(14, 8, 14, bottomSpace),
              children: [
                // Asymmetric Receive Date card (Best-Flutter-UI-Templates signature)
                TemplateCard(
                  asymmetricCorner: true,
                  padding: const EdgeInsets.fromLTRB(14, 12, 18, 12),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.calendar_month,
                          color: scheme.primary,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Ngày nhận hàng',
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              receiveDateStr,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            setState(() => _receiveDate = DateTime.now()),
                        child: const Text('Hôm nay'),
                      ),
                      FilledButton.tonal(
                        onPressed: _pickReceiveDate,
                        child: const Text('Sửa ngày'),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                // Two Gradient Action Cards
                Row(
                  children: [
                    Expanded(
                      child: GradientActionCard(
                        icon: Icons.qr_code_scanner_rounded,
                        title: 'Quét Barcode',
                        subtitle: 'Quét trực tiếp',
                        onTap: openBarcodeScanner,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GradientActionCard(
                        icon: Icons.document_scanner_rounded,
                        title: 'Chụp giấy',
                        subtitle: 'Tự chọn mã số',
                        colors: const [Color(0xFF005AA7), AppTheme.gs25Blue],
                        onTap: _openPhotoOcr,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // Quick Paste / Manual input card
                TemplateCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _quickInputController,
                          maxLines: 1,
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'Dán hoặc nhập mã barcode...',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            suffixIcon: IconButton(
                              tooltip: 'Dán từ bộ nhớ tạm',
                              onPressed: _pasteAndAddQuick,
                              icon: const Icon(Icons.paste, size: 18),
                            ),
                          ),
                          onSubmitted: (_) => _addFromQuickInput(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _addFromQuickInput,
                        style: FilledButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Tạo QR'),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),
                TemplateSectionTitle(
                  title: 'Danh sách mã QR',
                  trailing: _items.isEmpty
                      ? null
                      : TextButton.icon(
                          onPressed: _exportingPdf
                              ? null
                              : () => _exportPdf(share: true),
                          icon: const Icon(Icons.picture_as_pdf, size: 17),
                          label: const Text('Xuất PDF'),
                        ),
                ),
                const SizedBox(height: 6),

                if (_items.isEmpty)
                  TemplateCard(
                    padding: const EdgeInsets.symmetric(
                      vertical: 32,
                      horizontal: 20,
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.qr_code_2_rounded,
                          size: 54,
                          color: scheme.primary.withValues(alpha: 0.35),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Chưa có mã QR nào',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Chọn "Quét Barcode", "Chụp giấy" hoặc dán mã vào ô phía trên để tạo mã QR.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ...List.generate(_items.length, (index) {
                    final item = _items[index];
                    final fullQr = item.qrData(_receiveDate);

                    return TemplateCard(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      onTap: () => _openFullScreenViewer(index),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: scheme.primary.withValues(alpha: 0.2),
                              ),
                            ),
                            child: QrImageView(
                              data: fullQr,
                              version: QrVersions.auto,
                              size: 82,
                              gapless: false,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '#${index + 1}  •  ${item.barcode}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                SelectableText(
                                  fullQr,
                                  style: TextStyle(
                                    fontFamily: 'RobotoMono',
                                    fontSize: 12.5,
                                    color: scheme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Chạm để phóng to mã QR',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            children: [
                              IconButton(
                                tooltip: 'Sao chép chuỗi QR',
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.copy, size: 19),
                                onPressed: () async {
                                  await Clipboard.setData(
                                    ClipboardData(text: fullQr),
                                  );
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Đã sao chép: $fullQr'),
                                      duration: const Duration(seconds: 1),
                                    ),
                                  );
                                },
                              ),
                              IconButton(
                                tooltip: 'Xóa',
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 19,
                                  color: Colors.redAccent,
                                ),
                                onPressed: () =>
                                    setState(() => _items.removeAt(index)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FullScreenQrViewer extends StatefulWidget {
  final List<QrItem> items;
  final DateTime receiveDate;
  final int initialIndex;

  const _FullScreenQrViewer({
    required this.items,
    required this.receiveDate,
    required this.initialIndex,
  });

  @override
  State<_FullScreenQrViewer> createState() => _FullScreenQrViewerState();
}

class _FullScreenQrViewerState extends State<_FullScreenQrViewer> {
  late PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text('Mã QR ${_currentIndex + 1} / ${widget.items.length}'),
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: widget.items.length,
        onPageChanged: (i) => setState(() => _currentIndex = i),
        itemBuilder: (context, index) {
          final item = widget.items[index];
          final fullQr = item.qrData(widget.receiveDate);

          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: QrImageView(
                      data: fullQr,
                      version: QrVersions.auto,
                      size: 270,
                      gapless: false,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Barcode: ${item.barcode}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    fullQr,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'RobotoMono',
                      fontSize: 15,
                      color: AppTheme.gs25SkyBlue,
                    ),
                  ),
                  if (widget.items.length > 1) ...[
                    const SizedBox(height: 16),
                    const Text(
                      'Vuốt trái / phải để xem các mã khác',
                      style: TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
