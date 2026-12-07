import 'package:material_ui/material_ui.dart';

import 'screens/biometrics_screen.dart';
import 'screens/guide_screen.dart';
import 'screens/kyx_auth_screen.dart';
import 'screens/ocr_face_match_screen.dart';

void main() {
  runApp(const ValifyDemoApp());
}

/// Emulator → 10.0.2.2. Physical phone → your PC Wi‑Fi IP, e.g. http://10.10.8.172:8000
const defaultBffUrl = 'http://10.10.8.172:8000';

class ValifyDemoApp extends StatelessWidget {
  const ValifyDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Valify KYX Demo',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1A7F7A)),
        useMaterial3: true,
      ),
      home: const DemoHome(),
    );
  }
}

class DemoHome extends StatefulWidget {
  const DemoHome({super.key});

  @override
  State<DemoHome> createState() => _DemoHomeState();
}

class _DemoHomeState extends State<DemoHome> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Valify KYX demo'),
      ),
      body: IndexedStack(
        index: _tab,
        children: const [
          KyxAuthScreen(initialBffUrl: defaultBffUrl),
          BiometricsScreen(initialBffUrl: defaultBffUrl),
          OcrFaceMatchScreen(initialBffUrl: defaultBffUrl),
          GuideScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.shield_outlined),
            selectedIcon: Icon(Icons.shield),
            label: 'KYX',
          ),
          NavigationDestination(
            icon: Icon(Icons.face_retouching_natural_outlined),
            selectedIcon: Icon(Icons.face_retouching_natural),
            label: 'Liveness',
          ),
          NavigationDestination(
            icon: Icon(Icons.badge_outlined),
            selectedIcon: Icon(Icons.badge),
            label: 'OCR+Match',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book),
            label: 'Q&A',
          ),
        ],
      ),
    );
  }
}