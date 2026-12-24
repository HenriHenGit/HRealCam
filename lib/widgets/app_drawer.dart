import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Slide-out drawer styled after Best-Flutter-UI-Templates (HomeDrawer)
/// with HRealCam branding, pill-shaped active indicator, and theme toggle.
class AppDrawer extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onSelectTab;

  const AppDrawer({
    super.key,
    required this.currentIndex,
    required this.onSelectTab,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Drawer(
      backgroundColor: isDark ? const Color(0xFF0E1621) : const Color(0xFFF5F9FD),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header with HRealCam icon & gradient badge
            Container(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 78,
                    height: 78,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.gs25Blue.withValues(alpha: 0.35),
                          offset: const Offset(0, 6),
                          blurRadius: 14,
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        'assets/icon/hrealcam_icon.png',
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'HRealCam',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Camera • Quét Barcode • Tạo QR',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Divider(color: scheme.outlineVariant.withValues(alpha: 0.5)),
            const SizedBox(height: 8),

            _drawerItem(
              context: context,
              index: 0,
              icon: Icons.camera_alt_rounded,
              title: 'Chụp ảnh thời gian thực',
            ),
            _drawerItem(
              context: context,
              index: 1,
              icon: Icons.view_week_rounded,
              title: 'Quét Barcode (Excel / PDF)',
            ),
            _drawerItem(
              context: context,
              index: 2,
              icon: Icons.qr_code_2_rounded,
              title: 'Tạo mã QR (OFE +2 ngày)',
            ),

            const Spacer(),
            Divider(color: scheme.outlineVariant.withValues(alpha: 0.5)),

            // Theme toggle row
            ListTile(
              leading: Icon(
                isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                color: scheme.primary,
              ),
              title: Text(
                isDark ? 'Chế độ Nền trắng' : 'Chế độ Nền đen',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              trailing: Switch.adaptive(
                value: isDark,
                onChanged: (_) => ThemeController.instance.toggle(),
              ),
              onTap: () => ThemeController.instance.toggle(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                'HRealCam v2.0',
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _drawerItem({
    required BuildContext context,
    required int index,
    required IconData icon,
    required String title,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final selected = currentIndex == index;

    return Padding(
      padding: const EdgeInsets.only(right: 16, top: 2, bottom: 2),
      child: Material(
        color: selected
            ? scheme.primary.withValues(alpha: 0.14)
            : Colors.transparent,
        borderRadius: const BorderRadius.only(
          topRight: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
        child: InkWell(
          borderRadius: const BorderRadius.only(
            topRight: Radius.circular(28),
            bottomRight: Radius.circular(28),
          ),
          onTap: () {
            Navigator.of(context).pop();
            onSelectTab(index);
          },
          child: SizedBox(
            height: 50,
            child: Row(
              children: [
                Container(
                  width: 5,
                  height: 36,
                  decoration: BoxDecoration(
                    color: selected ? scheme.primary : Colors.transparent,
                    borderRadius: const BorderRadius.only(
                      topRight: Radius.circular(4),
                      bottomRight: Radius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Icon(
                  icon,
                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                  size: 22,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                      color: selected ? scheme.primary : scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
