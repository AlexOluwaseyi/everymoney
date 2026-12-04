import 'package:material_ui/material_ui.dart';

/// Bar colours for charts. Checked with the data-viz palette validator for
/// both light and dark surfaces: they stay apart for colour-blind readers
/// (CVD ΔE 14.5, target ≥ 8) and contrast with the background.
///
/// They are for *marks* (bars) only. Text amounts keep using
/// `context.money`, whose darker shades are readable as text.
const chartIncome = Color(0xFF00B894);
const chartSpent = Color(0xFFDC2626);
