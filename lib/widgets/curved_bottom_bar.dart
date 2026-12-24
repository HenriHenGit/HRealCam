import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Curved notched bottom bar with a floating center gradient action button,
/// adapted from Best-Flutter-UI-Templates (FitnessApp BottomBarView).
class CurvedBottomBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onCenterAction;
  final IconData centerIcon;
  final bool centerBusy;
  final bool isDark;
  final VoidCallback onToggleTheme;

  const CurvedBottomBar({
    super.key,
    required this.currentIndex,
    required this.onTabSelected,
    required this.onCenterAction,
    required this.centerIcon,
    this.centerBusy = false,
    required this.isDark,
    required this.onToggleTheme,
  });

  @override
  Widget build(BuildContext context) {
    final barBg = isDark ? const Color(0xFF101C2C) : Colors.white;
    final bottomPad = MediaQuery.of(context).padding.bottom;

    return SizedBox(
      height: 82 + bottomPad,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          // Curved notched bar
          PhysicalShape(
            color: barBg,
            elevation: 16,
            shadowColor: AppTheme.gs25Blue.withValues(alpha: 0.25),
            clipper: _CurvedTabClipper(radius: 38),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 62,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: _NavTabButton(
                            icon: Icons.camera_alt_rounded,
                            label: 'Camera',
                            selected: currentIndex == 0,
                            onTap: () => onTabSelected(0),
                          ),
                        ),
                        Expanded(
                          child: _NavTabButton(
                            icon: Icons.view_week_rounded,
                            label: 'Quét mã',
                            selected: currentIndex == 1,
                            onTap: () => onTabSelected(1),
                          ),
                        ),
                        const SizedBox(width: 72),
                        Expanded(
                          child: _NavTabButton(
                            icon: Icons.qr_code_2_rounded,
                            label: 'Tạo QR',
                            selected: currentIndex == 2,
                            onTap: () => onTabSelected(2),
                          ),
                        ),
                        Expanded(
                          child: _NavTabButton(
                            icon: isDark
                                ? Icons.light_mode_rounded
                                : Icons.dark_mode_rounded,
                            label: isDark ? 'Nền sáng' : 'Nền tối',
                            selected: false,
                            onTap: onToggleTheme,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: bottomPad),
              ],
            ),
          ),

          // Center floating gradient button
          Positioned(
            bottom: 24 + bottomPad,
            child: Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [AppTheme.gs25Blue, AppTheme.gs25SkyBlue],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.gs25Blue.withValues(alpha: 0.45),
                    offset: const Offset(0, 6),
                    blurRadius: 14,
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: centerBusy ? null : onCenterAction,
                  child: Center(
                    child: centerBusy
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : Icon(centerIcon, color: Colors.white, size: 28),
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

class _NavTabButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavTabButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = selected ? scheme.primary : scheme.onSurfaceVariant;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 23, color: color),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: selected ? FontWeight.bold : FontWeight.w500,
              color: color,
            ),
          ),
          if (selected)
            Container(
              margin: const EdgeInsets.only(top: 2),
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: scheme.primary,
                shape: BoxShape.circle,
              ),
            ),
        ],
      ),
    );
  }
}

/// Exact notch curve from Best-Flutter-UI-Templates TabClipper.
class _CurvedTabClipper extends CustomClipper<Path> {
  final double radius;

  const _CurvedTabClipper({this.radius = 38.0});

  @override
  Path getClip(Size size) {
    final path = Path();
    final v = radius * 2;
    path.lineTo(0, 0);
    path.arcTo(
      Rect.fromLTWH(0, 0, radius, radius),
      _degToRad(180),
      _degToRad(90),
      false,
    );
    path.arcTo(
      Rect.fromLTWH(((size.width / 2) - v / 2) - radius + v * 0.04, 0, radius, radius),
      _degToRad(270),
      _degToRad(70),
      false,
    );
    path.arcTo(
      Rect.fromLTWH((size.width / 2) - v / 2, -v / 2, v, v),
      _degToRad(160),
      _degToRad(-140),
      false,
    );
    path.arcTo(
      Rect.fromLTWH((size.width - ((size.width / 2) - v / 2)) - v * 0.04, 0, radius, radius),
      _degToRad(200),
      _degToRad(70),
      false,
    );
    path.arcTo(
      Rect.fromLTWH(size.width - radius, 0, radius, radius),
      _degToRad(270),
      _degToRad(90),
      false,
    );
    path.lineTo(size.width, 0);
    path.lineTo(size.width, size.height);
    path.lineTo(0, size.height);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(_CurvedTabClipper oldClipper) => oldClipper.radius != radius;

  double _degToRad(double degree) => (math.pi / 180) * degree;
}
