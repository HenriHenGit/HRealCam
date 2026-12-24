import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/watermark_config.dart';

class EditInfoSheet extends StatefulWidget {
  final WatermarkConfig initialConfig;
  final String autoAddress;
  final String autoArea;
  final String autoCity;
  final ValueChanged<WatermarkConfig> onConfigChanged;
  final Future<void> Function() onRefreshGps;

  const EditInfoSheet({
    super.key,
    required this.initialConfig,
    required this.autoAddress,
    required this.autoArea,
    required this.autoCity,
    required this.onConfigChanged,
    required this.onRefreshGps,
  });

  @override
  State<EditInfoSheet> createState() => _EditInfoSheetState();
}

class _EditInfoSheetState extends State<EditInfoSheet> {
  late WatermarkConfig _config;
  late TextEditingController _addressController;
  late TextEditingController _areaController;
  late TextEditingController _cityController;
  late TextEditingController _noteController;
  late DateTime _selectedDateTime;
  bool _refreshingGps = false;
  int _wheelResetKey = 0;

  static const int _minYear = 2020;
  static const int _maxYear = 2035;

  static const List<int> _presetColors = [
    0xFFFFFFFF, // White
    0xFFFFEB3B, // Yellow
    0xFFFF9800, // Orange
    0xFF4CAF50, // Green
    0xFF00E5FF, // Cyan
    0xFFFF5252, // Red
    0xFF000000, // Black
  ];

  @override
  void initState() {
    super.initState();
    _config = widget.initialConfig;
    _selectedDateTime = _config.customDateTime ?? DateTime.now();
    _addressController = TextEditingController(
      text: _config.customAddress.isNotEmpty
          ? _config.customAddress
          : widget.autoAddress,
    );
    _areaController = TextEditingController(
      text: _config.customArea.isNotEmpty ? _config.customArea : widget.autoArea,
    );
    _cityController = TextEditingController(
      text: _config.customCity.isNotEmpty ? _config.customCity : widget.autoCity,
    );
    _noteController = TextEditingController(text: _config.customNote);
  }

  @override
  void dispose() {
    _addressController.dispose();
    _areaController.dispose();
    _cityController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _update(WatermarkConfig next) {
    setState(() => _config = next);
    widget.onConfigChanged(next);
  }

  void _updateDateTime({
    int? year,
    int? month,
    int? day,
    int? hour,
    int? minute,
    int? second,
  }) {
    final y = year ?? _selectedDateTime.year;
    final m = month ?? _selectedDateTime.month;
    final maxDay = DateUtils.getDaysInMonth(y, m);
    final d = (day ?? _selectedDateTime.day).clamp(1, maxDay);
    final h = hour ?? _selectedDateTime.hour;
    final min = minute ?? _selectedDateTime.minute;
    final s = second ?? _selectedDateTime.second;

    _selectedDateTime = DateTime(y, m, d, h, min, s);
    _update(_config.copyWith(customDateTime: _selectedDateTime));
  }

  void _resetDefaults() {
    _selectedDateTime = DateTime.now();
    _addressController.text = widget.autoAddress;
    _areaController.text = widget.autoArea;
    _cityController.text = widget.autoCity;
    _noteController.text = '';
    _wheelResetKey++;
    _update(const WatermarkConfig());
  }

  Widget _buildWheel({
    required int itemCount,
    required int initialItem,
    required String Function(int index) labelBuilder,
    required ValueChanged<int> onSelected,
  }) {
    final safeInit = initialItem.clamp(0, itemCount - 1);
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Stack(
        alignment: Alignment.center,
        children: [
          IgnorePointer(
            child: Container(
              height: 34,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          ListWheelScrollView.useDelegate(
            key: ValueKey('${_wheelResetKey}_${itemCount}_$safeInit'),
            controller: FixedExtentScrollController(initialItem: safeInit),
            itemExtent: 34,
            diameterRatio: 1.35,
            magnification: 1.12,
            useMagnifier: true,
            physics: const FixedExtentScrollPhysics(),
            onSelectedItemChanged: onSelected,
            childDelegate: ListWheelChildBuilderDelegate(
              childCount: itemCount,
              builder: (_, i) => Center(
                child: Text(
                  labelBuilder(i),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScrollWheelDateTimePicker(ColorScheme scheme) {
    final yearCount = _maxYear - _minYear + 1;
    final yearIndex = (_selectedDateTime.year - _minYear).clamp(0, yearCount - 1);
    final maxDay = DateUtils.getDaysInMonth(
      _selectedDateTime.year,
      _selectedDateTime.month,
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.25)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Ngày',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ),
              Expanded(
                child: Text(
                  'Tháng',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ),
              Expanded(
                child: Text(
                  'Năm',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
          SizedBox(
            height: 112,
            child: Row(
              children: [
                _buildWheel(
                  itemCount: maxDay,
                  initialItem: _selectedDateTime.day - 1,
                  labelBuilder: (i) => '${i + 1}',
                  onSelected: (i) => _updateDateTime(day: i + 1),
                ),
                _buildWheel(
                  itemCount: 12,
                  initialItem: _selectedDateTime.month - 1,
                  labelBuilder: (i) => 'thg ${i + 1}',
                  onSelected: (i) => _updateDateTime(month: i + 1),
                ),
                _buildWheel(
                  itemCount: yearCount,
                  initialItem: yearIndex,
                  labelBuilder: (i) => '${_minYear + i}',
                  onSelected: (i) => _updateDateTime(year: _minYear + i),
                ),
              ],
            ),
          ),
          const Divider(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Giờ',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ),
              Expanded(
                child: Text(
                  'Phút',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ),
              Expanded(
                child: Text(
                  'Giây',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
          SizedBox(
            height: 112,
            child: Row(
              children: [
                _buildWheel(
                  itemCount: 24,
                  initialItem: _selectedDateTime.hour,
                  labelBuilder: (i) => i.toString().padLeft(2, '0'),
                  onSelected: (i) => _updateDateTime(hour: i),
                ),
                _buildWheel(
                  itemCount: 60,
                  initialItem: _selectedDateTime.minute,
                  labelBuilder: (i) => i.toString().padLeft(2, '0'),
                  onSelected: (i) => _updateDateTime(minute: i),
                ),
                _buildWheel(
                  itemCount: 60,
                  initialItem: _selectedDateTime.second,
                  labelBuilder: (i) => i.toString().padLeft(2, '0'),
                  onSelected: (i) => _updateDateTime(second: i),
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
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: DraggableScrollableSheet(
        initialChildSize: 0.78,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        expand: false,
        builder: (context, scrollController) {
          return Container(
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
            ),
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
                  child: Row(
                    children: [
                      Icon(Icons.edit_note, color: scheme.primary),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Chỉnh sửa thông tin camera',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _resetDefaults,
                        icon: const Icon(Icons.restart_alt, size: 18),
                        label: const Text('Mặc định'),
                      ),
                      IconButton(
                        tooltip: 'Đóng',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.all(16),
                    children: [
                      // ROW 1: DATE & TIME
                      _sectionHeader(
                        icon: Icons.access_time,
                        title: 'Hàng 1: Ngày & Giờ',
                        value: _config.showDateTime,
                        onChanged: (v) =>
                            _update(_config.copyWith(showDateTime: v)),
                      ),
                      if (_config.showDateTime) ...[
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Sửa ngày giờ thủ công'),
                          subtitle: Text(
                            _config.useCustomDateTime
                                ? 'Lướt bánh xe bên dưới để chỉnh'
                                : 'Đang dùng thời gian thực tự động',
                          ),
                          value: _config.useCustomDateTime,
                          onChanged: (v) => _update(
                            _config.copyWith(
                              useCustomDateTime: v,
                              customDateTime: _selectedDateTime,
                            ),
                          ),
                        ),
                        if (_config.useCustomDateTime)
                          _buildScrollWheelDateTimePicker(scheme),
                        Text(
                          'Định dạng hiển thị:',
                          style: TextStyle(
                            fontSize: 13,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: WatermarkConfig.availableDateFormats
                              .map((fmt) {
                            final selected = _config.dateFormat == fmt;
                            return ChoiceChip(
                              label: Text(
                                DateFormat(fmt).format(
                                  _config.useCustomDateTime
                                      ? _selectedDateTime
                                      : DateTime.now(),
                                ),
                                style: const TextStyle(fontSize: 12),
                              ),
                              selected: selected,
                              onSelected: (_) =>
                                  _update(_config.copyWith(dateFormat: fmt)),
                            );
                          }).toList(),
                        ),
                      ],
                      const Divider(height: 26),

                      // ROW 2: STREET ADDRESS
                      _sectionHeader(
                        icon: Icons.location_on,
                        title: 'Hàng 2: Địa chỉ',
                        value: _config.showAddress,
                        onChanged: (v) =>
                            _update(_config.copyWith(showAddress: v)),
                      ),
                      if (_config.showAddress) ...[
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Sửa địa chỉ thủ công'),
                          subtitle: Text(
                            _config.useCustomAddress
                                ? 'Đang dùng địa chỉ bạn nhập'
                                : (widget.autoAddress.isNotEmpty
                                    ? 'GPS: ${widget.autoAddress}'
                                    : 'Chưa lấy được địa chỉ GPS'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          value: _config.useCustomAddress,
                          onChanged: (v) => _update(
                            _config.copyWith(
                              useCustomAddress: v,
                              customAddress: _addressController.text.trim(),
                            ),
                          ),
                        ),
                        if (_config.useCustomAddress)
                          TextField(
                            controller: _addressController,
                            onChanged: (val) => _update(
                              _config.copyWith(customAddress: val.trim()),
                            ),
                            decoration: InputDecoration(
                              labelText: 'Địa chỉ (Hàng 2)',
                              hintText: 'VD: 9 Đoàn Văn Bơ',
                              border: const OutlineInputBorder(),
                              suffixIcon: IconButton(
                                tooltip: 'Điền từ GPS',
                                icon: const Icon(Icons.my_location),
                                onPressed: () {
                                  if (widget.autoAddress.isNotEmpty) {
                                    _addressController.text =
                                        widget.autoAddress;
                                    _update(
                                      _config.copyWith(
                                        customAddress: widget.autoAddress,
                                      ),
                                    );
                                  }
                                },
                              ),
                            ),
                          ),
                      ],
                      const Divider(height: 26),

                      // ROW 3: AREA
                      _sectionHeader(
                        icon: Icons.map_outlined,
                        title: 'Hàng 3: Khu vực',
                        value: _config.showArea,
                        onChanged: (v) =>
                            _update(_config.copyWith(showArea: v)),
                      ),
                      if (_config.showArea) ...[
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Sửa khu vực thủ công'),
                          subtitle: Text(
                            _config.useCustomArea
                                ? 'Đang dùng khu vực bạn nhập'
                                : (widget.autoArea.isNotEmpty
                                    ? 'GPS: ${widget.autoArea}'
                                    : 'Chưa lấy được khu vực GPS'),
                          ),
                          value: _config.useCustomArea,
                          onChanged: (v) => _update(
                            _config.copyWith(
                              useCustomArea: v,
                              customArea: _areaController.text.trim(),
                            ),
                          ),
                        ),
                        if (_config.useCustomArea)
                          TextField(
                            controller: _areaController,
                            onChanged: (val) => _update(
                              _config.copyWith(customArea: val.trim()),
                            ),
                            decoration: InputDecoration(
                              labelText: 'Khu vực (Hàng 3)',
                              hintText: 'VD: Thành phố Hồ Chí Minh',
                              border: const OutlineInputBorder(),
                              suffixIcon: IconButton(
                                tooltip: 'Điền từ GPS',
                                icon: const Icon(Icons.my_location),
                                onPressed: () {
                                  if (widget.autoArea.isNotEmpty) {
                                    _areaController.text = widget.autoArea;
                                    _update(
                                      _config.copyWith(
                                        customArea: widget.autoArea,
                                      ),
                                    );
                                  }
                                },
                              ),
                            ),
                          ),
                      ],
                      const Divider(height: 26),

                      // ROW 4: CITY
                      _sectionHeader(
                        icon: Icons.location_city,
                        title: 'Hàng 4: Thành phố / Tỉnh',
                        value: _config.showCity,
                        onChanged: (v) =>
                            _update(_config.copyWith(showCity: v)),
                      ),
                      if (_config.showCity) ...[
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Sửa thành phố thủ công'),
                          subtitle: Text(
                            _config.useCustomCity
                                ? 'Đang dùng tên bạn nhập'
                                : (widget.autoCity.isNotEmpty
                                    ? 'GPS: ${widget.autoCity}'
                                    : 'Chưa lấy được từ GPS'),
                          ),
                          value: _config.useCustomCity,
                          onChanged: (v) => _update(
                            _config.copyWith(
                              useCustomCity: v,
                              customCity: _cityController.text.trim(),
                            ),
                          ),
                        ),
                        if (_config.useCustomCity)
                          TextField(
                            controller: _cityController,
                            onChanged: (val) => _update(
                              _config.copyWith(customCity: val.trim()),
                            ),
                            decoration: InputDecoration(
                              labelText: 'Thành phố / Tỉnh (Hàng 4)',
                              hintText: 'VD: Hồ Chí Minh',
                              border: const OutlineInputBorder(),
                              suffixIcon: IconButton(
                                tooltip: 'Điền từ GPS',
                                icon: const Icon(Icons.my_location),
                                onPressed: () {
                                  if (widget.autoCity.isNotEmpty) {
                                    _cityController.text = widget.autoCity;
                                    _update(
                                      _config.copyWith(
                                        customCity: widget.autoCity,
                                      ),
                                    );
                                  }
                                },
                              ),
                            ),
                          ),
                      ],
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _refreshingGps
                              ? null
                              : () async {
                                  setState(() => _refreshingGps = true);
                                  await widget.onRefreshGps();
                                  if (mounted) {
                                    setState(() => _refreshingGps = false);
                                  }
                                },
                          icon: _refreshingGps
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.refresh, size: 18),
                          label: const Text('Cập nhật lại vị trí GPS'),
                        ),
                      ),
                      const Divider(height: 24),

                      // CUSTOM NOTE
                      _sectionHeader(
                        icon: Icons.notes,
                        title: 'Ghi chú thêm (tùy chọn)',
                        value: _config.showNote,
                        onChanged: (v) =>
                            _update(_config.copyWith(showNote: v)),
                      ),
                      if (_config.showNote) ...[
                        const SizedBox(height: 8),
                        TextField(
                          controller: _noteController,
                          maxLines: 2,
                          onChanged: (val) =>
                              _update(_config.copyWith(customNote: val)),
                          decoration: const InputDecoration(
                            labelText: 'Nội dung ghi chú',
                            hintText: 'VD: Giao hàng cửa hàng GS25',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ],
                      const Divider(height: 26),

                      // FONT & APPEARANCE
                      const Text(
                        'Kiểu chữ & Giao diện',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Kiểu chữ (Font Việt hóa):',
                        style: TextStyle(
                          fontSize: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: WatermarkFont.values.map((f) {
                          return ChoiceChip(
                            label: Text(
                              f.label,
                              style: TextStyle(
                                fontFamily: f.fontFamily,
                                fontSize: 13,
                              ),
                            ),
                            selected: _config.font == f,
                            onSelected: (_) =>
                                _update(_config.copyWith(font: f)),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Vị trí hiển thị:',
                        style: TextStyle(
                          fontSize: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: WatermarkPosition.values.map((pos) {
                          return ChoiceChip(
                            label: Text(pos.label),
                            selected: _config.position == pos,
                            onSelected: (_) =>
                                _update(_config.copyWith(position: pos)),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          const Text('Cỡ chữ: '),
                          Expanded(
                            child: Slider(
                              value: _config.fontSize,
                              min: 10,
                              max: 24,
                              divisions: 14,
                              label: _config.fontSize.round().toString(),
                              onChanged: (v) =>
                                  _update(_config.copyWith(fontSize: v)),
                            ),
                          ),
                          Text('${_config.fontSize.round()}'),
                        ],
                      ),
                      Row(
                        children: [
                          const Text('Nền mờ: '),
                          Expanded(
                            child: Slider(
                              value: _config.backgroundOpacity,
                              min: 0.0,
                              max: 0.85,
                              divisions: 17,
                              label: _config.backgroundOpacity <= 0.01
                                  ? 'Tắt'
                                  : '${(_config.backgroundOpacity * 100).round()}%',
                              onChanged: (v) => _update(
                                _config.copyWith(backgroundOpacity: v),
                              ),
                            ),
                          ),
                          Text(
                            _config.backgroundOpacity <= 0.01
                                ? 'Tắt'
                                : '${(_config.backgroundOpacity * 100).round()}%',
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text('Màu chữ:'),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        children: _presetColors.map((colorVal) {
                          final isSelected = _config.textColorValue == colorVal;
                          return GestureDetector(
                            onTap: () => _update(
                              _config.copyWith(textColorValue: colorVal),
                            ),
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: Color(colorVal),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isSelected
                                      ? scheme.primary
                                      : scheme.outline,
                                  width: isSelected ? 3 : 1.5,
                                ),
                              ),
                              child: isSelected
                                  ? Icon(
                                      Icons.check,
                                      size: 18,
                                      color: colorVal == 0xFF000000
                                          ? Colors.white
                                          : Colors.black,
                                    )
                                  : null,
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _sectionHeader({
    required IconData icon,
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Row(
      children: [
        Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ),
        Switch.adaptive(value: value, onChanged: onChanged),
      ],
    );
  }
}
