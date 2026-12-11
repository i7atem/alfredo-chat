import 'package:flutter/material.dart';

/// Home-only visual palette. Edit these values to tune the dashboard without
/// changing application services, navigation, or the global theme mode.
abstract final class HomeVisualTokens {
  static const midnightTop = Color(0xFF10051D);
  static const midnightBottom = Color(0xFF05030B);
  static const lightBackground = Color(0xFFF6F3FF);
  static const darkGlass = Color(0xB30D0718);
  static const lightGlass = Color(0xEFFFFFFF);
  static const violet = Color(0xFF8B45D6);
  static const amber = Color(0xFFE6B85C);
  static const statusGold = Color(0xFFFFD978);
  static const gold = Color(0xFFFFD978);
  static const error = Color(0xFFE5484D);
  static const ink = Color(0xFFF8F5FF);
  static const muted = Color(0xFFD8C9E8);
  static const lightInk = Color(0xFF29234F);
  static const lightMuted = Color(0xFF77718F);
  static const roomGradients = <List<Color>>[
    [Color(0xFF7137A8), Color(0xFF211333)],
    [Color(0xFF9A702F), Color(0xFF3B2059)],
    [Color(0xFF6B3CA0), Color(0xFF24133E)],
    [Color(0xFF9A633A), Color(0xFF4C326C)],
    [Color(0xFF8A642B), Color(0xFF39245B)],
    [Color(0xFF75409A), Color(0xFF392B70)],
  ];
}
