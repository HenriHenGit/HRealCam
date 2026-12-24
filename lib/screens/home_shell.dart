import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../widgets/app_drawer.dart';
import '../widgets/curved_bottom_bar.dart';
import 'barcode_inventory_screen.dart';
import 'camera_screen.dart';
import 'qr_generator_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey<CameraScreenState> _cameraKey = GlobalKey<CameraScreenState>();
  final GlobalKey<BarcodeInventoryScreenState> _inventoryKey =
      GlobalKey<BarcodeInventoryScreenState>();
  final GlobalKey<QrGeneratorScreenState> _qrKey =
      GlobalKey<QrGeneratorScreenState>();

  int _currentIndex = 0;
  bool _isCapturing = false;

  void _openDrawer() {
    _scaffoldKey.currentState?.openDrawer();
  }

  void _selectTab(int index) {
    if (index == _currentIndex) return;
    setState(() {
      _currentIndex = index;
      _isCapturing = false;
    });
  }

  void _onCenterAction() {
    switch (_currentIndex) {
      case 0:
        _cameraKey.currentState?.capturePhoto();
        break;
      case 1:
        _inventoryKey.currentState?.openScanner();
        break;
      case 2:
        _qrKey.currentState?.openBarcodeScanner();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget body;
    switch (_currentIndex) {
      case 1:
        body = BarcodeInventoryScreen(
          key: _inventoryKey,
          onOpenDrawer: _openDrawer,
        );
        break;
      case 2:
        body = QrGeneratorScreen(
          key: _qrKey,
          onOpenDrawer: _openDrawer,
        );
        break;
      case 0:
      default:
        body = CameraScreen(
          key: _cameraKey,
          onOpenDrawer: _openDrawer,
          onCapturingChanged: (busy) {
            if (mounted && busy != _isCapturing) {
              setState(() => _isCapturing = busy);
            }
          },
        );
        break;
    }

    return Scaffold(
      key: _scaffoldKey,
      extendBody: true,
      drawer: AppDrawer(
        currentIndex: _currentIndex,
        onSelectTab: _selectTab,
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: body,
      ),
      bottomNavigationBar: CurvedBottomBar(
        currentIndex: _currentIndex,
        onTabSelected: _selectTab,
        onCenterAction: _onCenterAction,
        centerIcon: _currentIndex == 0
            ? Icons.camera_alt_rounded
            : Icons.qr_code_scanner_rounded,
        centerBusy: _currentIndex == 0 && _isCapturing,
        isDark: isDark,
        onToggleTheme: () => ThemeController.instance.toggle(),
      ),
    );
  }
}
