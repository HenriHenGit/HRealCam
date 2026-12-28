import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'generated_barcode_view.dart';

class TfQuantityDialogResult {
  final String barcode;
  final int quantity;

  const TfQuantityDialogResult({
    required this.barcode,
    required this.quantity,
  });
}

Future<TfQuantityDialogResult?> showTfQuantitySheet(
  BuildContext context, {
  required String initialBarcode,
  int initialQuantity = 1,
  bool allowEditBarcode = false,
  bool allowEmptyBarcode = false,
  bool showBarcodeSection = true,
  Uint8List? capturedImageBytes,
  String? photoPath,
  String title = 'Nhập số lượng hàng TF',
  String confirmLabel = 'Xác nhận',
}) {
  return showModalBottomSheet<TfQuantityDialogResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: false,
    enableDrag: false,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => _TfQuantitySheetContent(
      initialBarcode: initialBarcode,
      initialQuantity: initialQuantity < 1 ? 1 : initialQuantity,
      allowEditBarcode: allowEditBarcode,
      allowEmptyBarcode: allowEmptyBarcode,
      showBarcodeSection: showBarcodeSection,
      capturedImageBytes: capturedImageBytes,
      photoPath: photoPath,
      title: title,
      confirmLabel: confirmLabel,
    ),
  );
}

class _TfQuantitySheetContent extends StatefulWidget {
  final String initialBarcode;
  final int initialQuantity;
  final bool allowEditBarcode;
  final bool allowEmptyBarcode;
  final bool showBarcodeSection;
  final Uint8List? capturedImageBytes;
  final String? photoPath;
  final String title;
  final String confirmLabel;

  const _TfQuantitySheetContent({
    required this.initialBarcode,
    required this.initialQuantity,
    required this.allowEditBarcode,
    required this.allowEmptyBarcode,
    required this.showBarcodeSection,
    required this.capturedImageBytes,
    required this.photoPath,
    required this.title,
    required this.confirmLabel,
  });

  @override
  State<_TfQuantitySheetContent> createState() =>
      _TfQuantitySheetContentState();
}

class _TfQuantitySheetContentState extends State<_TfQuantitySheetContent> {
  static const int _sliderMax = 50;

  late int _quantity;
  late TextEditingController _qtyController;
  late TextEditingController _barcodeController;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _quantity = widget.initialQuantity < 1 ? 1 : widget.initialQuantity;
    _qtyController = TextEditingController(text: '$_quantity');
    _barcodeController = TextEditingController(text: widget.initialBarcode);
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _barcodeController.dispose();
    super.dispose();
  }

  void _setQuantity(int next, {bool updateText = true}) {
    final clamped = next < 1 ? 1 : (next > 99999 ? 99999 : next);
    setState(() {
      _quantity = clamped;
      _errorText = null;
      if (updateText) {
        final text = '$clamped';
        _qtyController.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
      }
    });
  }

  void _onTextChanged(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      setState(() => _errorText = 'Vui lòng nhập số lượng >= 1');
      return;
    }
    final parsed = int.tryParse(trimmed);
    if (parsed == null || parsed < 1) {
      setState(() => _errorText = 'Số lượng phải là số nguyên >= 1');
      return;
    }
    _setQuantity(parsed, updateText: false);
  }

  void _submit() {
    final barcode = widget.showBarcodeSection
        ? _barcodeController.text.trim()
        : '';
    if (widget.showBarcodeSection &&
        !widget.allowEmptyBarcode &&
        barcode.isEmpty) {
      setState(() => _errorText = 'Mã barcode không được để trống');
      return;
    }
    final parsed = int.tryParse(_qtyController.text.trim());
    if (parsed == null || parsed < 1) {
      setState(() => _errorText = 'Vui lòng nhập số lượng >= 1');
      return;
    }
    Navigator.of(context).pop(
      TfQuantityDialogResult(barcode: barcode, quantity: parsed),
    );
  }

  Widget _buildPhotoThumbnail() {
    if (widget.capturedImageBytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.memory(
          widget.capturedImageBytes!,
          width: 72,
          height: 92,
          fit: BoxFit.cover,
        ),
      );
    }
    if (widget.photoPath != null &&
        widget.photoPath!.isNotEmpty &&
        File(widget.photoPath!).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.file(
          File(widget.photoPath!),
          width: 72,
          height: 92,
          fit: BoxFit.cover,
        ),
      );
    }
    return Container(
      width: 72,
      height: 92,
      decoration: BoxDecoration(
        color: Colors.black12,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Icon(Icons.photo_camera_outlined, size: 28),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final sliderVal = _quantity.clamp(1, _sliderMax).toDouble();

    return Padding(
      padding: EdgeInsets.fromLTRB(18, 16, 18, 18 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppTheme.gs25Blue.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.inventory_2_rounded,
                    color: AppTheme.gs25Blue,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Đóng',
                  onPressed: () => Navigator.of(context).pop(null),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Photo thumbnail + Barcode preview or optional input
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _buildPhotoThumbnail(),
                const SizedBox(width: 12),
                Expanded(
                  child: !widget.showBarcodeSection
                      ? const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Chế độ TF nhanh (Real-time)',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Chọn hoặc nhập số lượng bên dưới để gắn trực tiếp lên ảnh vừa chụp.',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        )
                      : widget.allowEditBarcode
                          ? TextField(
                              controller: _barcodeController,
                              decoration: InputDecoration(
                                labelText: widget.allowEmptyBarcode
                                    ? 'Mã Barcode (không bắt buộc)'
                                    : 'Mã Barcode',
                                hintText: widget.allowEmptyBarcode
                                    ? 'Để trống nếu sản phẩm không có mã'
                                    : null,
                                isDense: true,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              style: const TextStyle(
                                fontFamily: 'RobotoMono',
                                fontWeight: FontWeight.w600,
                              ),
                              onChanged: (_) => setState(() {}),
                            )
                          : GeneratedBarcodeView(
                              data: _barcodeController.text,
                              height: 44,
                              showText: true,
                              textFontSize: 12,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                            ),
                ),
              ],
            ),

            const SizedBox(height: 14),

            // Live stamp preview: X<quantity> in size 30 warm yellow-white with shadow
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF101C2C),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Nhãn hiển thị trên ảnh',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Số lượng ở góc trái • Real-time ở góc phải',
                          style: TextStyle(
                            color: Colors.white54,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    'X$_quantity',
                    style: const TextStyle(
                      fontFamily: 'SVNArial',
                      color: Color(0xFFFFF5B8),
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      shadows: [
                        Shadow(
                          color: Colors.black87,
                          blurRadius: 3,
                          offset: Offset(1.2, 1.2),
                        ),
                        Shadow(
                          color: Colors.black45,
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Direct input + -/+ buttons
            Row(
              children: [
                IconButton.filledTonal(
                  onPressed: _quantity > 1
                      ? () => _setQuantity(_quantity - 1)
                      : null,
                  icon: const Icon(Icons.remove_rounded),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _qtyController,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'RobotoMono',
                    ),
                    decoration: InputDecoration(
                      labelText: 'Số lượng TF (nhập trực tiếp)',
                      errorText: _errorText,
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onChanged: _onTextChanged,
                    onSubmitted: (_) => _submit(),
                  ),
                ),
                const SizedBox(width: 10),
                IconButton.filledTonal(
                  onPressed: () => _setQuantity(_quantity + 1),
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),

            const SizedBox(height: 8),

            // Slider (default 1, range 1..50)
            Row(
              children: [
                Text(
                  '1',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Expanded(
                  child: Slider(
                    value: sliderVal,
                    min: 1,
                    max: _sliderMax.toDouble(),
                    divisions: _sliderMax - 1,
                    label: '$_quantity',
                    onChanged: (v) => _setQuantity(v.round()),
                  ),
                ),
                Text(
                  '$_sliderMax+',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(null),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Hủy'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.gs25Blue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.check_rounded, size: 20),
                    label: Text(
                      '${widget.confirmLabel} (X$_quantity)',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
