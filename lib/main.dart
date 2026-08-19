import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'features/lock/lock_gate.dart';
import 'home_shell.dart';

void main() {
  runApp(const ProviderScope(child: SpineApp()));
}

class SpineApp extends StatelessWidget {
  const SpineApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Spine',
      themeMode: ThemeMode.system,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF6B4423),
        useMaterial3: true,
        // Material 3's default light surface off a brown seed is still
        // near-white - too stark against wooden shelves. A warm parchment
        // background reads more like a library than a hospital.
        scaffoldBackgroundColor: const Color(0xFFF3E8D6),
        appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF6B4423), foregroundColor: Colors.white),
      ),
      // Dark mode left to Material 3's auto-derived palette from the same
      // seed - no hand-picked overrides here, unlike the light theme.
      darkTheme: ThemeData(colorSchemeSeed: const Color(0xFF6B4423), useMaterial3: true, brightness: Brightness.dark),
      home: const LockGate(child: HomeShell()),
    );
  }
}
