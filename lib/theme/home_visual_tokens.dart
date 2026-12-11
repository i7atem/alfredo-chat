import 'package:flutter/material.dart';

/// Home-only visual palette. Edit these values to tune the dashboard without
/// changing application services, navigation, or the global theme mode.
abstract final class HomeVisualTokens {
  static const midnightTop = Color(0xFF10051D);
  static const midnightBottom = Color(0xFF05030B);
  static const lightBackground = Color(0xFFF6F3FF);
  static const darkGlass = Color(0xB30D0718);
  static const lightGlass = Color(0xEFFFFFFF);
  static const pink = Color(0xFF9C20FF);
  static const orange = Color(0xFFFFC52E);
  static const turquoise = Color(0xFFB45CFF);
  static const gold = Color(0xFFFFC52E);
  static const error = Color(0xFFE5484D);
  static const ink = Color(0xFFF8F5FF);
  static const muted = Color(0xFFD8C9E8);
  static const lightInk = Color(0xFF29234F);
  static const lightMuted = Color(0xFF77718F);
  static const roomGradients = <List<Color>>[
    [Color(0xFF5B3B9D), Color(0xFF29245F)],
    [Color(0xFFB43C79), Color(0xFF48245F)],
    [Color(0xFF167E86), Color(0xFF243A70)],
    [Color(0xFF9A633A), Color(0xFF4C326C)],
    [Color(0xFF5266B4), Color(0xFF29245F)],
    [Color(0xFF9D4F8E), Color(0xFF392B70)],
  ];
}
