import 'package:flutter/material.dart';

import 'gallery_design.dart';
import 'home.dart';

void main() => runApp(const SoraApp());

class SoraApp extends StatelessWidget {
  const SoraApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Sora',
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        primary: accent,
        surface: paper,
        onSurface: ink,
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: Color(0xffe9e2f5),
        height: 68,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
      ),
      chipTheme: ChipThemeData(
        selectedColor: const Color(0xffe5dff3),
        backgroundColor: Colors.white,
        side: BorderSide.none,
        shape: const StadiumBorder(),
      ),
    ),
    home: const GalleryHome(),
  );
}
