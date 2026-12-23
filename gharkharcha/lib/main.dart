import 'package:flutter/material.dart';
import 'pages/login_page.dart';

void main() {
  runApp(const GharKharchaApp());
}

class GharKharchaApp extends StatelessWidget {
  const GharKharchaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GharKharcha',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2E7D32),
          brightness: Brightness.light,
        ),
        fontFamily: 'Roboto',
      ),
      home: const LoginPage(),
    );
  }
}
