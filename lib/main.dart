import 'package:flutter/material.dart';

import 'home_page.dart';
import 'odin_service.dart';

void main() => runApp(OdinApp(service: OdinService()));

class OdinApp extends StatelessWidget {
  const OdinApp({super.key, required this.service});

  final OdinService service;

  static ThemeData _theme(Brightness brightness) => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFFB3261E),
      brightness: brightness,
    ),
  );

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'ODIN Puls',
    theme: _theme(Brightness.light),
    darkTheme: _theme(Brightness.dark),
    home: HomePage(service: service),
  );
}
