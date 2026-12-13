import 'package:flutter/material.dart';
import '../services/app_theme.dart';

/// Shared Alfredo palette bridge for the dashboard and its room cards.
/// Keep the global colors in AlfredoTokens to prevent visual drift.
abstract final class HomeVisualTokens {
  static const midnightTop = Color(0xFF2E1065);
  static const midnightBottom = AlfredoTokens.background;
  static const lightBackground = AlfredoTokens.lightBackground;
  static const surface = AlfredoTokens.surface;
  static const surfaceElevated = AlfredoTokens.surfaceElevated;
  static const darkGlass = Color(0xD9220F45);
  static const lightGlass = Color(0xEFFFFFFF);
  static const violet = AlfredoTokens.primary;
  static const amber = Color(0xFFF59E0B);
  static const statusGold = AlfredoTokens.gold;
  static const gold = AlfredoTokens.gold;
  static const error = AlfredoTokens.errorDark;
  static const ink = AlfredoTokens.textPrimary;
  static const muted = AlfredoTokens.textSecondary;
  static const lightInk = AlfredoTokens.lightText;
  static const lightMuted = AlfredoTokens.lightMuted;
  static const roomGradients = <List<Color>>[
    [Color(0xFF5B21B6), Color(0xFF170A2E)],
    [Color(0xFF7C3AED), Color(0xFF220F45)],
    [Color(0xFF6D28D9), Color(0xFF170A2E)],
    [Color(0xFF9333EA), Color(0xFF2E1065)],
    [Color(0xFFF59E0B), Color(0xFF32105F)],
    [Color(0xFF7E22CE), Color(0xFF1E0B3A)],
  ];
}
