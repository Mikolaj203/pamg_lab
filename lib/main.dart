import 'package:flutter/material.dart';
import 'login.dart';

// Punkt wejścia aplikacji – uruchamia główny widget
void main() {
  runApp(const MyApp());
}

// Główny widget aplikacji (bez stanu)
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GeoTracker', // nazwa aplikacji
      debugShowCheckedModeBanner: false, // ukrycie banera "debug"
      theme: ThemeData(
        // Motyw Material 3 generowany z koloru bazowego (teal – morski/turkusowy)
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      // Ekran startowy – logowanie
      home: const LoginPage(),
    );
  }
}