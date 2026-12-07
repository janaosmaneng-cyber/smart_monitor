import 'package:flutter/material.dart';
import 'screens.dart';
import 'services.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = SmartHomeController();
  await controller.initialize();
  runApp(SmartHomeApp(controller: controller));
}

class SmartHomeApp extends StatelessWidget {
  final SmartHomeController controller;
  const SmartHomeApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Smart Home',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: kBg,
        colorScheme: ColorScheme.fromSeed(seedColor: kBlue),
      ),
      home: HomeScreen(controller: controller),
    );
  }
}
