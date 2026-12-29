import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Family used for the app's proportional (UI) text on [platform], or `null`
/// to keep that platform's own UI font.
///
/// Only Windows is pinned: the Windows build was tuned against Segoe UI. Every
/// other platform already defaults to a font that looks native there — Roboto
/// on Android, San Francisco on Apple — and naming a Windows family on those
/// platforms just drops the text into an arbitrary fallback.
String? uiFontFamilyFor(TargetPlatform platform) => switch (platform) {
  TargetPlatform.windows => 'Segoe UI',
  _ => null,
};

/// Families tried, in order, when the primary UI font lacks a glyph.
///
/// On Windows the engine resolves CJK fallback through the system font
/// fallback chain, which happily mixes Japanese faces (Meiryo, Yu Gothic, MS
/// Gothic) into Chinese text — on a machine with both zh and ja fonts
/// installed that shows up as mixed glyph forms, drifting weights and
/// baselines within the same line. Pinning the Simplified Chinese face first
/// keeps every Han character in one family.
///
/// The list is safe on every platform: families that are not installed are
/// skipped. The non-Windows entries cover macOS (PingFang SC), Linux/Android
/// (Noto Sans CJK SC) and the default Roboto/Segoe UI for Latin text.
const List<String> uiFontFamilyFallback = <String>[
  'Microsoft YaHei UI',
  'Microsoft YaHei',
  'PingFang SC',
  'Noto Sans CJK SC',
  'Noto Sans SC',
  'Source Han Sans SC',
  'Roboto',
  'Segoe UI',
];

/// Family used for identifiers, JSON, HTTP payloads and log lines on
/// [platform] — anything where column alignment carries meaning.
///
/// Each platform gets the monospace face it actually ships. Naming a family
/// that does not exist on the running platform (Consolas on Android or Linux)
/// leaves the engine to substitute something arbitrary, which is how the Logs
/// screen ended up in a proportional face that mangled its columns.
String monoFontFamilyFor(TargetPlatform platform) => switch (platform) {
  TargetPlatform.windows => 'Consolas',
  TargetPlatform.macOS || TargetPlatform.iOS => 'Menlo',
  TargetPlatform.linux => 'DejaVu Sans Mono',
  // Android and Fuchsia both resolve the generic alias to their system
  // monospace face (Droid Sans Mono), which is exactly right.
  TargetPlatform.android || TargetPlatform.fuchsia => 'monospace',
};

/// The monospace family for the platform this build is running on.
///
/// Prefer [monoStyle], which also attaches [kMonoFontFamilyFallback]; this
/// getter exists for the call sites that build a `TextStyle` field by field.
String get monoFontFamily => monoFontFamilyFor(defaultTargetPlatform);

/// Extra families tried when the platform's primary mono face lacks a glyph.
///
/// None of these are guaranteed to exist, so they only ever widen coverage;
/// the platform family above is what actually renders.
///
/// The CJK entries mirror [uiFontFamilyFallback] so Chinese inside code blocks,
/// identifiers and JSON never falls back to a Japanese face either.
const List<String> kMonoFontFamilyFallback = <String>[
  'monospace',
  'Cascadia Mono',
  'Consolas',
  'Roboto Mono',
  'DejaVu Sans Mono',
  'Liberation Mono',
  'Noto Sans Mono',
  'Courier New',
  'Microsoft YaHei UI',
  'Microsoft YaHei',
  'Noto Sans CJK SC',
];

/// [base] restyled as monospace, keeping its size, weight and colour.
///
/// Use this instead of assigning `fontFamily` by hand: a bare family name drops
/// the fallback chain and hard-codes one platform's font, which is exactly how
/// both the Linux and the Android monospace regressions happened.
TextStyle monoStyle(TextStyle? base) => (base ?? const TextStyle()).copyWith(
  fontFamily: monoFontFamily,
  fontFamilyFallback: kMonoFontFamilyFallback,
);
