import 'package:flutter/material.dart';

/// Semantic UI icons, all from Material's rounded set: one family, so
/// weights and corners match across the app. A section reads as current by
/// its colour and pill, not by switching to another glyph. Brand artwork is
/// not recolored into an icon glyph.
abstract final class AppIcons {
  static const today = Icons.home_rounded;
  static const content = Icons.grid_view_rounded;
  static const tools = Icons.handyman_rounded;
  static const music = Icons.music_note_rounded;
  static const calendar = Icons.calendar_month_rounded;
  static const mine = Icons.person_rounded;
  static const saved = Icons.folder_rounded;
  static const bookmark = Icons.bookmark_rounded;
  static const appearance = Icons.brightness_6_rounded;
  static const material = Icons.layers_rounded;
  static const search = Icons.search_rounded;
  static const close = Icons.close_rounded;
}
