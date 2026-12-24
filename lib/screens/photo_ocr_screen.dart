import 'dart:io';

import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/qr_item.dart';

class PhotoOcrScreen extends StatefulWidget {
  const PhotoOcrScreen({super.key});

  @override
  State<PhotoOcrScreen> createState() => _PhotoOcrScreenState();
}

class _PhotoOcrScreenState extends State<PhotoOcrScreen> {
  final ImagePicker _picker = ImagePicker();
  final TextRecognizer _textRecognizer = TextRecognizer(
    script: TextRecognitionScript.latin,
  );

  final List<String> _photoPaths = [];

  /// All raw detected text lines (preserving scan order)
  final List<String> _allDetectedRaw = [];

  /// Numeric codes matching length >= _minDigits (auto-selected)
  final List<String> _numericCodes = [];

  /// All other non-numeric or shorter lines
  final List<String> _otherLines = [];

  final Set<String> _selectedLines = {};
  final TextEditingController _pasteController = TextEditingController();
  bool _isProcessing = false;
  int _minDigits = 9;

  @override
  void dispose() {
    _textRecognizer.close();
    _pasteController.dispose();
    super.dispose();
  }

  bool _isNumericWithMinLength(String compact) {
    return RegExp('^\\d{$_minDigits,}\$').hasMatch(compact);
  }

  void _reclassifyAndAutoSelect() {
    _numericCodes.clear();
    _otherLines.clear();
    _selectedLines.clear();

    for (final raw in _allDetectedRaw) {
      final compact = raw.replaceAll(' ', '');
      if (_isNumericWithMinLength(compact)) {
        if (!_numericCodes.contains(compact)) {
          _numericCodes.add(compact);
        }
      } else {
        if (!_otherLines.contains(raw)) {
          _otherLines.add(raw);
        }
      }
    }

    _selectedLines.addAll(_numericCodes);
    _syncSelectedToEditor();
  }

  void _changeMinDigits(int nextVal) {
    final clamped = nextVal.clamp(4, 20);
    if (clamped == _minDigits) return;
    setState(() {
      _minDigits = clamped;
      _reclassifyAndAutoSelect();
    });
  }

  Future<void> _captureOrPick(ImageSource source) async {
    try {
      final XFile? file = await _picker.pickImage(
        source: source,
        imageQuality: 95,
      );
      if (file == null) return;

      setState(() {
        _isProcessing = true;
        _photoPaths.add(file.path);
      });

      final inputImage = InputImage.fromFilePath(file.path);
      final recognized = await _textRecognizer.processImage(inputImage);

      final prevCount = _numericCodes.length;
      final newLines = <String>[];
      for (final block in recognized.blocks) {
        for (final line in block.lines) {
          final text = line.text.trim();
          if (text.isNotEmpty &&
              !_allDetectedRaw.contains(text) &&
              !newLines.contains(text)) {
            newLines.add(text);
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _allDetectedRaw.addAll(newLines);
        _reclassifyAndAutoSelect();
        _isProcessing = false;
      });

      final addedNumeric = _numericCodes.length - prevCount;
      if (newLines.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không nhận diện được chữ nào từ ảnh vừa chụp.'),
          ),
        );
      } else if (addedNumeric > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Đã tự động chọn $addedNumeric mã số'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isProcessing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi nhận diện chữ: $e')),
      );
    }
  }

  void _toggleLine(String line) {
    setState(() {
      if (_selectedLines.contains(line)) {
        _selectedLines.remove(line);
      } else {
        _selectedLines.add(line);
      }
      _syncSelectedToEditor();
    });
  }

  void _syncSelectedToEditor() {
    final ordered = <String>[
      ..._numericCodes.where(_selectedLines.contains),
      ..._otherLines.where(_selectedLines.contains),
    ];
    _pasteController.text = ordered.join('\n');
  }

  Future<void> _copySelected() async {
    final text = _pasteController.text.trim();
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Đã sao chép các mã đã chọn vào bộ nhớ tạm'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final clipText = data?.text?.trim();
    if (clipText == null || clipText.isEmpty) return;

    setState(() {
      if (_pasteController.text.trim().isEmpty) {
        _pasteController.text = clipText;
      } else {
        _pasteController.text = '${_pasteController.text.trim()}\n$clipText';
      }
    });
  }

  void _submitToQr() {
    final codes = QrFormula.parseBarcodesFromText(_pasteController.text);
    if (codes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng chọn hoặc dán ít nhất 1 mã barcode.'),
        ),
      );
      return;
    }
    Navigator.of(context).pop(codes);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasAnyDetected = _numericCodes.isNotEmpty || _otherLines.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chụp tờ giấy & Quét mã'),
        actions: [
          if (_numericCodes.isNotEmpty)
            TextButton(
              onPressed: () {
                setState(() {
                  final allNumSelected =
                      _numericCodes.every(_selectedLines.contains);
                  if (allNumSelected) {
                    _selectedLines.removeAll(_numericCodes);
                  } else {
                    _selectedLines.addAll(_numericCodes);
                  }
                  _syncSelectedToEditor();
                });
              },
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              child: Text(
                _numericCodes.every(_selectedLines.contains)
                    ? 'Bỏ chọn'
                    : 'Chọn tất cả',
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          // Top capture actions
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _isProcessing
                        ? null
                        : () => _captureOrPick(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt),
                    label: const Text('Chụp tờ giấy'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isProcessing
                        ? null
                        : () => _captureOrPick(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library),
                    label: const Text('Chọn từ ảnh'),
                  ),
                ),
              ],
            ),
          ),

          // Adjustable min-digits setting bar (default >= 9)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: scheme.primary.withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                Icon(Icons.tune, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Tự chọn số từ (ký tự):',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                ),
                IconButton(
                  tooltip: 'Giảm',
                  visualDensity: VisualDensity.compact,
                  onPressed: _minDigits > 4
                      ? () => _changeMinDigits(_minDigits - 1)
                      : null,
                  icon: const Icon(Icons.remove_circle_outline, size: 22),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '≥ $_minDigits',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Tăng',
                  visualDensity: VisualDensity.compact,
                  onPressed: _minDigits < 20
                      ? () => _changeMinDigits(_minDigits + 1)
                      : null,
                  icon: const Icon(Icons.add_circle_outline, size: 22),
                ),
              ],
            ),
          ),

          if (_isProcessing)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 10),
                  Text('Đang đọc chữ trên tờ giấy...'),
                ],
              ),
            ),

          if (_photoPaths.isNotEmpty)
            SizedBox(
              height: 64,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: _photoPaths.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, idx) => ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(
                    File(_photoPaths[idx]),
                    width: 64,
                    height: 64,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),

          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (hasAnyDetected) ...[
                  // FULL VERTICAL LIST OF AUTO-SELECTED CODES
                  if (_numericCodes.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: scheme.primary.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.check_circle,
                                size: 18,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Mã tự động chọn',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: scheme.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${_numericCodes.where(_selectedLines.contains).length}/${_numericCodes.length}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: scheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ...List.generate(_numericCodes.length, (i) {
                            final code = _numericCodes[i];
                            final selected = _selectedLines.contains(code);
                            return InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => _toggleLine(code),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                  horizontal: 4,
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 28,
                                      child: Text(
                                        '${i + 1}.',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        code,
                                        style: const TextStyle(
                                          fontFamily: 'RobotoMono',
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      selected
                                          ? Icons.check_box
                                          : Icons.check_box_outline_blank,
                                      size: 20,
                                      color: selected
                                          ? scheme.primary
                                          : scheme.onSurfaceVariant,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // OTHER DETECTED TEXT LINES
                  if (_otherLines.isNotEmpty) ...[
                    Text(
                      'Các đoạn chữ khác:',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: _otherLines.map((line) {
                        final selected = _selectedLines.contains(line);
                        return FilterChip(
                          label: Text(
                            line,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          selected: selected,
                          onSelected: (_) => _toggleLine(line),
                        );
                      }).toList(),
                    ),
                  ],
                  const Divider(height: 24),
                ] else ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: scheme.primary.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Text(
                      'Chụp tờ A4 (1 mã hoặc nhiều mã một lượt).\n'
                      'Mọi dãy số từ $_minDigits ký tự trở lên sẽ tự động chọn và hiện thành danh sách gọn gàng bên dưới.',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Editable / Paste text area
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Danh sách mã để tạo QR (mỗi dòng 1 mã):',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _copySelected,
                      icon: const Icon(Icons.copy, size: 16),
                      label: const Text('Copy'),
                    ),
                    TextButton.icon(
                      onPressed: _pasteFromClipboard,
                      icon: const Icon(Icons.paste, size: 16),
                      label: const Text('Dán'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _pasteController,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    hintText:
                        'Các mã tự động chọn sẽ hiện tại đây...\nHoặc dán / chỉnh sửa trực tiếp.',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),

          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _submitToQr,
                  icon: const Icon(Icons.qr_code_2),
                  label: const Text(
                    'Tạo mã QR từ danh sách trên',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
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
