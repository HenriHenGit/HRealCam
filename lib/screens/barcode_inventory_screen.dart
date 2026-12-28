import 'dart:io';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/qr_item.dart';
import '../models/tf_product_item.dart';
import '../models/watermark_config.dart';
import '../services/barcode_export_service.dart';
import '../services/watermark_service.dart';
import '../theme/app_theme.dart';
import '../widgets/generated_barcode_view.dart';
import '../widgets/template_ui.dart';
import '../widgets/tf_quantity_sheet.dart';
import 'barcode_scan_screen.dart';
import 'tf_barcode_scan_screen.dart';
import 'tf_photo_capture_screen.dart';

class BarcodeInventoryScreen extends StatefulWidget {
  final VoidCallback? onOpenDrawer;

  const BarcodeInventoryScreen({super.key, this.onOpenDrawer});

  @override
  State<BarcodeInventoryScreen> createState() => BarcodeInventoryScreenState();
}

class BarcodeInventoryScreenState extends State<BarcodeInventoryScreen> {
  static const _prefsKey = 'barcode_inventory_list_v1';
  static const _tfPrefsKey = 'tf_product_inventory_list_v1';

  final List<String> _barcodes = [];
  final List<TfProductItem> _tfItems = [];
  final TextEditingController _manualController = TextEditingController();

  bool _isTfMode = false;
  bool _allowDuplicates = true;
  bool _exporting = false;
  bool _updatingItem = false;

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
      final savedTf = prefs.getStringList(_tfPrefsKey);
      if (!mounted) return;
      setState(() {
        if (saved != null) {
          _barcodes
            ..clear()
            ..addAll(saved);
        }
        if (savedTf != null) {
          _tfItems
            ..clear()
            ..addAll(
              savedTf
                  .map((s) {
                    try {
                      return TfProductItem.fromJson(s);
                    } catch (_) {
                      return null;
                    }
                  })
                  .whereType<TfProductItem>(),
            );
        }
      });
    } catch (_) {}
  }

  Future<void> _persistBarcodes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefsKey, _barcodes);
    } catch (_) {}
  }

  Future<void> _persistTfItems() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _tfPrefsKey,
        _tfItems.map((e) => e.toJson()).toList(),
      );
    } catch (_) {}
  }

  /// Called by HomeShell center action button or Hero Action Card.
  Future<void> openScanner() async {
    if (_isTfMode) {
      await _openTfScanner();
      return;
    }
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
      await _persistBarcodes();
    }
  }

  Future<void> _openTfScanner() async {
    final result = await Navigator.of(context).push<List<TfProductItem>>(
      MaterialPageRoute(
        builder: (_) => const TfBarcodeScanScreen(),
      ),
    );
    if (result != null && result.isNotEmpty && mounted) {
      setState(() {
        _tfItems.addAll(result);
      });
      await _persistTfItems();
    }
  }

  Future<void> _openTfPhotoCapture() async {
    final result = await Navigator.of(context).push<List<TfProductItem>>(
      MaterialPageRoute(
        builder: (_) => const TfPhotoCaptureScreen(),
      ),
    );
    if (result != null && result.isNotEmpty && mounted) {
      setState(() {
        _tfItems.addAll(result);
      });
      await _persistTfItems();
    }
  }

  Future<void> _addManual() async {
    final codes = QrFormula.parseBarcodesFromText(_manualController.text);
    if (codes.isEmpty) return;
    FocusScope.of(context).unfocus();

    if (_isTfMode) {
      final firstCode = codes.first;
      final res = await showTfQuantitySheet(
        context,
        initialBarcode: firstCode,
        initialQuantity: 1,
        allowEditBarcode: true,
        title: 'Thêm sản phẩm TF thủ công',
        confirmLabel: 'Thêm TF',
      );
      if (res == null || !mounted) return;
      final now = DateTime.now();
      setState(() {
        _tfItems.add(
          TfProductItem(
            id: '${now.millisecondsSinceEpoch}_${_tfItems.length + 1}',
            barcode: res.barcode,
            quantity: res.quantity,
            scannedAt: now,
          ),
        );
      });
      _manualController.clear();
      await _persistTfItems();
      return;
    }

    setState(() {
      for (final code in codes) {
        if (_allowDuplicates || !_barcodes.contains(code)) {
          _barcodes.add(code);
        }
      }
    });
    _manualController.clear();
    await _persistBarcodes();
  }

  Future<void> _editTfItem(int index) async {
    final current = _tfItems[index];
    final res = await showTfQuantitySheet(
      context,
      initialBarcode: current.barcode,
      initialQuantity: current.quantity,
      allowEditBarcode: true,
      allowEmptyBarcode: true,
      photoPath: current.displayPhotoPath,
      title: 'Chỉnh sửa sản phẩm TF',
      confirmLabel: 'Lưu thay đổi',
    );
    if (res == null || !mounted) return;

    final qtyChanged = res.quantity != current.quantity;
    var updated = current.copyWith(
      barcode: res.barcode,
      quantity: res.quantity,
    );

    if (qtyChanged &&
        current.rawPhotoPath != null &&
        current.rawPhotoPath!.isNotEmpty) {
      final rawFile = File(current.rawPhotoPath!);
      if (await rawFile.exists()) {
        setState(() => _updatingItem = true);
        try {
          final rawBytes = await rawFile.readAsBytes();
          final newWatermarkedPath =
              await WatermarkService.applyTfWatermarkAndSave(
            imageBytes: rawBytes,
            config: const WatermarkConfig(),
            lines: current.watermarkLines,
            quantity: res.quantity,
            itemId: current.id,
            deviceOrientation: current.deviceOrientation,
            previousWatermarkedPath: current.watermarkedPhotoPath,
            saveToGallery: true,
          );
          updated = updated.copyWith(watermarkedPhotoPath: newWatermarkedPath);
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Không thể cập nhật lại ảnh TF: $e')),
            );
          }
        } finally {
          if (mounted) setState(() => _updatingItem = false);
        }
      }
    }

    if (!mounted) return;
    setState(() {
      _tfItems[index] = updated;
    });
    await _persistTfItems();
  }

  Future<void> _deleteTfItem(int index) async {
    final removed = _tfItems[index];
    setState(() => _tfItems.removeAt(index));
    await _persistTfItems();
    await WatermarkService.deleteTfPhotoFiles(
      rawPhotoPath: removed.rawPhotoPath,
      watermarkedPhotoPath: removed.watermarkedPhotoPath,
    );
  }

  Future<void> _clearCurrentList() async {
    if (_isTfMode) {
      if (_tfItems.isEmpty) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Xóa toàn bộ danh sách TF?'),
          content: Text(
            'Sẽ xóa ${_tfItems.length} sản phẩm TF cùng ảnh lưu tạm trong app.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
              child: const Text('Xóa tất cả'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      final toDelete = List<TfProductItem>.from(_tfItems);
      setState(() => _tfItems.clear());
      await _persistTfItems();
      for (final item in toDelete) {
        await WatermarkService.deleteTfPhotoFiles(
          rawPhotoPath: item.rawPhotoPath,
          watermarkedPhotoPath: item.watermarkedPhotoPath,
        );
      }
    } else {
      if (_barcodes.isEmpty) return;
      setState(() => _barcodes.clear());
      await _persistBarcodes();
    }
  }

  Future<void> _exportExcel() async {
    if (_exporting) return;
    if (_isTfMode ? _tfItems.isEmpty : _barcodes.isEmpty) return;

    setState(() => _exporting = true);
    try {
      if (_isTfMode) {
        await BarcodeExportService.exportTfExcel(_tfItems);
      } else {
        await BarcodeExportService.exportExcel(_barcodes);
      }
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
    if (_exporting) return;
    if (_isTfMode ? _tfItems.isEmpty : _barcodes.isEmpty) return;

    setState(() => _exporting = true);
    try {
      if (_isTfMode) {
        if (share) {
          await BarcodeExportService.shareTfPdf(_tfItems);
        } else {
          await BarcodeExportService.previewAndPrintTfPdf(_tfItems);
        }
      } else {
        if (share) {
          await BarcodeExportService.sharePdf(_barcodes);
        } else {
          await BarcodeExportService.previewAndPrintPdf(_barcodes);
        }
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
    final subtitleText = _isTfMode
        ? 'Hiển thị ảnh sản phẩm ở trên + mã vạch đã tạo + số lượng TF'
        : 'Hiển thị mã vạch + số barcode khổ A4';

    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.print, color: primary),
              title: const Text('Xem trước / In PDF'),
              subtitle: Text(subtitleText),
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

  void _openBarcodeReview({
    required String barcode,
    int? quantity,
    String? photoPath,
    bool initialShowPhoto = false,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BarcodeReviewScreen(
          barcode: barcode,
          quantity: quantity,
          photoPath: photoPath,
          initialShowPhoto: initialShowPhoto,
        ),
      ),
    );
  }

  Widget _buildModeSwitcher(ColorScheme scheme, bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF152233)
              : AppTheme.gs25Blue.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark
                ? AppTheme.gs25BrightBlue.withValues(alpha: 0.16)
                : AppTheme.gs25Blue.withValues(alpha: 0.12),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: _SegmentButton(
                icon: Icons.view_week_rounded,
                label: 'Quét thường (${_barcodes.length})',
                selected: !_isTfMode,
                onTap: () => setState(() => _isTfMode = false),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _SegmentButton(
                icon: Icons.inventory_2_rounded,
                label: 'TF Sản phẩm (${_tfItems.length})',
                selected: _isTfMode,
                onTap: () => setState(() => _isTfMode = true),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRegularItemCard(int index, ColorScheme scheme) {
    final code = _barcodes[index];
    return TemplateCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      onTap: () => _openBarcodeReview(barcode: code),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                alignment: Alignment.center,
                child: Text(
                  '${index + 1}',
                  style: TextStyle(
                    color: scheme.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  code,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'RobotoMono',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Xem phóng to mã vạch',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.zoom_out_map_rounded,
                  size: 18,
                  color: scheme.primary,
                ),
                onPressed: () => _openBarcodeReview(barcode: code),
              ),
              IconButton(
                tooltip: 'Sao chép',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.copy, size: 18),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: code));
                  if (!mounted) return;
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
                  await _persistBarcodes();
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          GeneratedBarcodeView(
            data: code,
            height: 48,
            showText: true,
            textFontSize: 12,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          ),
        ],
      ),
    );
  }

  Widget _buildTfItemCard(int index, ColorScheme scheme) {
    final item = _tfItems[index];
    final photoPath = item.displayPhotoPath;
    final hasPhoto = photoPath != null && File(photoPath).existsSync();
    final timeStr = DateFormat('HH:mm dd/MM').format(item.scannedAt);

    return TemplateCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Product photo thumbnail (tap to view watermarked TF photo)
          GestureDetector(
            onTap: () => _openBarcodeReview(
              barcode: item.barcode,
              quantity: item.quantity,
              photoPath: photoPath,
              initialShowPhoto: hasPhoto,
            ),
            child: Stack(
              children: [
                Container(
                  width: 80,
                  height: 112,
                  decoration: BoxDecoration(
                    color: Colors.black12,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: scheme.primary.withValues(alpha: 0.25),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: hasPhoto
                      ? Image.file(
                          File(photoPath),
                          fit: BoxFit.cover,
                          cacheWidth: 240,
                        )
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.image_not_supported_outlined,
                              size: 24,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Không ảnh',
                              style: TextStyle(
                                fontSize: 10,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                ),
                Positioned(
                  right: 4,
                  bottom: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'X${item.quantity}',
                      style: const TextStyle(
                        color: Color(0xFFFFF5B8),
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),

          // Right side: header + actions + generated barcode image
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '#${index + 1}',
                        style: TextStyle(
                          color: scheme.primary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF101C2C),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'SL: X${item.quantity}',
                        style: const TextStyle(
                          color: Color(0xFFFFF5B8),
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        timeStr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Sửa mã / số lượng',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: scheme.primary,
                      ),
                      onPressed:
                          _updatingItem ? null : () => _editTfItem(index),
                    ),
                    IconButton(
                      tooltip: 'Xóa',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      padding: EdgeInsets.zero,
                      icon: const Icon(
                        Icons.delete_outline,
                        size: 19,
                        color: Colors.redAccent,
                      ),
                      onPressed: () => _deleteTfItem(index),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: () => _openBarcodeReview(
                    barcode: item.barcode,
                    quantity: item.quantity,
                    photoPath: photoPath,
                    initialShowPhoto: !item.hasBarcode && hasPhoto,
                  ),
                  child: item.hasBarcode
                      ? GeneratedBarcodeView(
                          data: item.barcode,
                          height: 40,
                          showText: true,
                          textFontSize: 11.5,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                        )
                      : Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: scheme.primary.withValues(alpha: 0.22),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.photo_camera_back_rounded,
                                size: 20,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Sản phẩm không có barcode',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Nhấn để xem ảnh hoặc bấm Sửa để thêm mã',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final bottomSpace = 92.0 + MediaQuery.of(context).padding.bottom;

    final totalTfQty = _tfItems.fold<int>(0, (sum, e) => sum + e.quantity);
    final hasActiveItems =
        _isTfMode ? _tfItems.isNotEmpty : _barcodes.isNotEmpty;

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
                      Text(
                        _isTfMode ? 'TF Sản phẩm' : 'Quét Barcode',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        _isTfMode
                            ? '${_tfItems.length} sản phẩm TF • Tổng SL: $totalTfQty'
                            : 'Đã quét ${_barcodes.length} mã sản phẩm',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (hasActiveItems)
                  IconButton(
                    tooltip: 'Xóa toàn bộ',
                    onPressed: _clearCurrentList,
                    icon: const Icon(Icons.delete_sweep_outlined),
                  ),
              ],
            ),
          ),

          // Mode Switcher: Quét thường | TF Sản phẩm
          _buildModeSwitcher(scheme, isDark),

          if (_exporting || _updatingItem)
            const LinearProgressIndicator(minHeight: 2),

          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(14, 6, 14, bottomSpace),
              children: [
                // Hero Gradient Action Card
                GradientActionCard(
                  icon: _isTfMode
                      ? Icons.add_a_photo_rounded
                      : Icons.qr_code_scanner_rounded,
                  title: _isTfMode
                      ? 'Quét TF Sản phẩm (Kèm ảnh)'
                      : 'Quét Barcode sản phẩm',
                  subtitle: _isTfMode
                      ? 'Quét mã, tự chụp ảnh gắn Real-time + nhập số lượng X'
                      : 'Chạm để mở máy quét liên tục hoặc bấm nút giữa',
                  colors: _isTfMode
                      ? const [Color(0xFF005AA7), Color(0xFF0099A8)]
                      : null,
                  onTap: openScanner,
                ),
                if (_isTfMode) ...[
                  const SizedBox(height: 10),
                  TemplateCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    onTap: _openTfPhotoCapture,
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: const Color(0xFF101C2C),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: const Icon(
                            Icons.camera_alt_rounded,
                            color: Color(0xFFFFF5B8),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Chụp ảnh TF không cần barcode',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Dùng khi mã vạch bị mờ/rách — chụp ảnh & gán số lượng X',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),

                // Options & Export actions card
                TemplateCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Column(
                    children: [
                      if (!_isTfMode) ...[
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
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _manualController,
                              maxLines: 1,
                              decoration: InputDecoration(
                                isDense: true,
                                hintText: _isTfMode
                                    ? 'Nhập mã sản phẩm TF thủ công...'
                                    : 'Nhập hoặc dán mã barcode...',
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
                            child: Text(_isTfMode ? 'Thêm TF' : 'Thêm'),
                          ),
                        ],
                      ),
                      if (hasActiveItems) ...[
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
                  title: _isTfMode
                      ? 'Danh sách TF đã quét'
                      : 'Danh sách đã quét',
                  trailing: Text(
                    _isTfMode
                        ? '${_tfItems.length} mã • SL: $totalTfQty'
                        : '${_barcodes.length} mã',
                    style: TextStyle(
                      color: scheme.primary,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(height: 6),

                if (!hasActiveItems)
                  TemplateCard(
                    padding: const EdgeInsets.symmetric(
                      vertical: 32,
                      horizontal: 20,
                    ),
                    child: Column(
                      children: [
                        Icon(
                          _isTfMode
                              ? Icons.inventory_2_outlined
                              : Icons.view_week_rounded,
                          size: 52,
                          color: scheme.primary.withValues(alpha: 0.35),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _isTfMode
                              ? 'Chưa có sản phẩm TF nào'
                              : 'Chưa quét mã sản phẩm nào',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _isTfMode
                              ? 'Quét mã vạch sản phẩm để tự chụp ảnh, nhập số lượng TF, xem/sửa/xóa và xuất Excel (2 cột) hoặc PDF kèm ảnh.'
                              : 'Chạm vào ảnh barcode sau khi quét để phóng to review, hoặc xuất Excel (.xlsx) / PDF mã vạch.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  )
                else if (_isTfMode)
                  ...List.generate(
                    _tfItems.length,
                    (index) => _buildTfItemCard(index, scheme),
                  )
                else
                  ...List.generate(
                    _barcodes.length,
                    (index) => _buildRegularItemCard(index, scheme),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SegmentButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? AppTheme.gs25Blue : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: AppTheme.gs25Blue.withValues(alpha: 0.28),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? Colors.white : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.bold : FontWeight.w600,
                  color: selected ? Colors.white : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
