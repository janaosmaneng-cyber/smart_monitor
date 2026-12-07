import 'package:flutter/material.dart';
import 'screens.dart';
import 'services.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = SmartMonitorController();
  await controller.initialize();
  runApp(SmartMonitorApp(controller: controller));
}

class SmartMonitorApp extends StatelessWidget {
  final SmartMonitorController controller;
  const SmartMonitorApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Smart Monitor AI',
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
            useMaterial3: true,
          ),
          home: controller.isAuthenticated
              ? MainNavigationShell(controller: controller)
              : LoginScreen(controller: controller),
        );
      },
    );
  }
}

class MainNavigationShell extends StatefulWidget {
  final SmartMonitorController controller;
  const MainNavigationShell({super.key, required this.controller});

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardScreen(
        controller: widget.controller,
        onOpenAiTab: () => setState(() => _selectedIndex = 1),
      ),
      AiDiagnosticsScreen(controller: widget.controller),
      DevicesAndSettingsScreen(controller: widget.controller),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Smart Monitor AI'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(child: Text(widget.controller.currentUser)),
          ),
        ],
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: KeyedSubtree(
          key: ValueKey<int>(_selectedIndex),
          child: pages[_selectedIndex],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Monitor'),
          NavigationDestination(icon: Icon(Icons.psychology_outlined), selectedIcon: Icon(Icons.psychology), label: 'AI'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Devices'),
        ],
      ),
    );
  }
}