import 'package:flutter/material.dart';

import '../features/home/home_screen.dart';
import 'aurel_theme.dart';

class AurelApp extends StatelessWidget {
  const AurelApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AUREL',
      debugShowCheckedModeBanner: false,
      theme: AurelTheme.dark(),
      home: const HomeScreen(),
    );
  }
}
