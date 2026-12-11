import 'package:flutter/material.dart';

/// Home-only visual palette. Edit these values to tune the dashboard without
/// changing application services, navigation, or the global theme mode.
abstract final class HomeVisualTokens {
  static const midnightTop = Color(0xFF2E1065);
  static const midnightBottom = Color(0xFF090316);
  static const lightBackground = Color(0xFFF6F3FF);
  static const darkGlass = Color(0xD9220F45);
  static const lightGlass = Color(0xEFFFFFFF);
  static const violet = Color(0xFF9333EA);
  static const amber = Color(0xFFF59E0B);
  static const statusGold = Color(0xFFFFD978);
  static const gold = Color(0xFFFFD978);
  static const error = Color(0xFFE5484D);
  static const ink = Color(0xFFF8F5FF);
  static const muted = Color(0xFFD8C9E8);
  static const lightInk = Color(0xFF29234F);
  static const lightMuted = Color(0xFF77718F);
  static const roomGradients = <List<Color>>[
    [Color(0xFF5B21B6), Color(0xFF170A2E)],
    [Color(0xFF7C3AED), Color(0xFF220F45)],
    [Color(0xFF6D28D9), Color(0xFF170A2E)],
    [Color(0xFF9333EA), Color(0xFF2E1065)],
    [Color(0xFFF59E0B), Color(0xFF32105F)],
    [Color(0xFF7E22CE), Color(0xFF1E0B3A)],
  ];
}
