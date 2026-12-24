import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/qr_item.dart';
import '../services/barcode_export_service.dart';
import '../theme/app_theme.dart';
import '../widgets/template_ui.dart';
import 'barcode_scan_screen.dart';

class BarcodeInventoryScreen extends StatefulWidget {
  final VoidCallback? onOpenDrawer;

  const BarcodeInventoryScreen({super.key, this.onOpenDrawer});

  @override
  State<BarcodeInventoryScreen> createState() => BarcodeInventoryScreenState();
}

class BarcodeInventoryScreenState extends State<BarcodeInventoryScreen> {
  static const _prefsKey = 'barcode_inventory_list_v1';

  final List<String> _barcodes = [];
  final TextEditingController _manualController = TextEditingController();
  bool _allowDuplicates = true;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  @override
  void dispose() {
    _manualController.dispose();
    super.dispose();
  }

  Future<void> _loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_prefsKey);
      if (saved != null && mounted) {
        setState(() {
          _barcodes
            ..clear()
            ..addAll(saved);
        });
      }
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefsKey, _barcodes);
    } catch (_) {}
  }

  Future<void> openScanner() async {
    final result = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute(
        builder: (_) => BarcodeScanScreen(
          allowDuplicates: _allowDuplicates,
          doneButtonLabelBuilder: (count) => 'Lưu $count mã đã quét',
        ),
      ),
    );
    if (result != null && result.isNotEmpty) {
      setState(() {
        for (final code in result) {
          if (_allowDuplicates || !_barcodes.contains(code)) {
            _barcodes.add(code);
          }
        }
      });
      await _persist();
    }
  }

  Future<void> _addManual() async {
    final codes = QrFormula.parseBarcodesFromText(_manualController.text);
    if (codes.isEmpty) return;
    setState(() {
      for (final code in codes) {
        if (_allowDuplicates || !_barcodes.contains(code)) {
          _barcodes.add(code);
        }
      }
    });
    _manualController.clear();
    FocusScope.of(context).unfocus();
    await _persist();
  }

  Future<void> _exportExcel() async {
    if (_barcodes.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    try {
      await BarcodeExportService.exportExcel(_barcodes);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi xuất Excel: $e')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportPdf({required bool share}) async {
    if (_barcodes.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    try {
      if (share) {
        await BarcodeExportService.sharePdf(_barcodes);
      } else {
        await BarcodeExportService.previewAndPrintPdf(_barcodes);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi xuất PDF: $e')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _showPdfOptions() {
    final primary = Theme.of(context).colorScheme.primary;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.print, color: primary),
              title: const Text('Xem trước / In PDF'),
              subtitle: const Text('Hiển thị mã vạch + số barcode khổ A4'),
              onTap: () {
                Navigator.of(ctx).pop();
                _exportPdf(share: false);
              },
            ),
            ListTile(
              leading: Icon(Icons.share, color: primary),
              title: const Text('Chia sẻ / Lưu file PDF'),
              subtitle: const Text('Gửi qua Zalo, Drive, Email hoặc lưu máy'),
              onTap: () {
                Navigator.of(ctx).pop();
                _exportPdf(share: true);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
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
                        'Quét Barcode',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Đã quét ${_barcodes.length} mã sản phẩm',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_barcodes.isNotEmpty)
                  IconButton(
                    tooltip: 'Xóa toàn bộ',
                    onPressed: () async {
                      setState(() => _barcodes.clear());
                      await _persist();
                    },
                    icon: const Icon(Icons.delete_sweep_outlined),
                  ),
              ],
            ),
          ),

          if (_exporting) const LinearProgressIndicator(minHeight: 2),

          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(14, 8, 14, bottomSpace),
              children: [
                // Hero Gradient Action Card (Best-Flutter-UI-Templates style)
                GradientActionCard(
                  icon: Icons.qr_code_scanner_rounded,
                  title: 'Quét Barcode sản phẩm',
                  subtitle: 'Chạm để mở máy quét liên tục hoặc bấm nút giữa',
                  onTap: openScanner,
                ),
                const SizedBox(height: 12),

                // Options & Export actions card
                TemplateCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.copy_all,
                            size: 18,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Cho phép quét trùng mã',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          Switch.adaptive(
                            value: _allowDuplicates,
                            onChanged: (v) =>
                                setState(() => _allowDuplicates = v),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _manualController,
                              maxLines: 1,
                              decoration: InputDecoration(
                                isDense: true,
                                hintText: 'Nhập hoặc dán mã barcode...',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                suffixIcon: IconButton(
                                  tooltip: 'Dán',
                                  icon: const Icon(Icons.paste, size: 18),
                                  onPressed: () async {
                                    final data = await Clipboard.getData(
                                      Clipboard.kTextPlain,
                                    );
                                    if (data?.text != null) {
                                      _manualController.text =
                                          data!.text!.trim();
                                    }
                                  },
                                ),
                              ),
                              onSubmitted: (_) => _addManual(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: _addManual,
                            style: FilledButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text('Thêm'),
                          ),
                        ],
                      ),
                      if (_barcodes.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: _exporting ? null : _exportExcel,
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF1B8A4B),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 11,
                                  ),
                                ),
                                icon: const Icon(Icons.table_chart, size: 19),
                                label: const Text(
                                  'Xuất Excel',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: _exporting ? null : _showPdfOptions,
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppTheme.gs25Blue,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 11,
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.picture_as_pdf,
                                  size: 19,
                                ),
                                label: const Text(
                                  'Xuất PDF',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 14),
                TemplateSectionTitle(
                  title: 'Danh sách đã quét',
                  trailing: Text(
                    '${_barcodes.length} mã',
                    style: TextStyle(
                      color: scheme.primary,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(height: 6),

                if (_barcodes.isEmpty)
                  TemplateCard(
                    padding: const EdgeInsets.symmetric(
                      vertical: 32,
                      horizontal: 20,
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.view_week_rounded,
                          size: 52,
                          color: scheme.primary.withValues(alpha: 0.35),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Chưa quét mã sản phẩm nào',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Quét bao nhiêu mã sẽ xuất đúng bấy nhiêu dòng vào Excel (.xlsx) hoặc PDF mã vạch.',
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
                  ...List.generate(_barcodes.length, (index) {
                    final code = _barcodes[index];
                    return TemplateCard(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: scheme.primary.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '${index + 1}',
                              style: TextStyle(
                                color: scheme.primary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: SelectableText(
                              code,
                              style: const TextStyle(
                                fontFamily: 'RobotoMono',
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Sao chép',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.copy, size: 18),
                            onPressed: () async {
                              await Clipboard.setData(
                                ClipboardData(text: code),
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Đã sao chép: $code'),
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
                            onPressed: () async {
                              setState(() => _barcodes.removeAt(index));
                              await _persist();
                            },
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
