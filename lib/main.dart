import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'features/home/presentation/pages/home_shell_page.dart';

/// Startup cepat: runApp langsung tanpa await apa pun.
/// - Locale id_ID diinit lazy via localeReadyProvider (background).
/// - Isar & SharedPreferences dibuka lazy via provider saat pertama dipakai.
void main() {
  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DuitKu',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: const HomeShellPage(),
    );
  }
}
