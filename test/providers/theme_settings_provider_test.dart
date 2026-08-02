import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tresor_one/core/theme.dart';
import 'package:tresor_one/models/theme_props.dart';
import 'package:tresor_one/providers/theme_settings_provider.dart';

void main() {
  group('ThemeSettingsNotifier.withInitial', () {
    test('starts with the supplied ThemeProps instead of defaults', () {
      SharedPreferences.setMockInitialValues({});
      const props = ThemeProps(
        themeMode: ThemeMode.dark,
        primaryColor: 0xFFFF7299,
        primaryColors: [0xFFFF7299],
        schemeVariant: 'neutral',
        pureBlack: true,
        textScaleFactor: 1.2,
      );

      final container = ProviderContainer(
        overrides: [
          themeSettingsProvider.overrideWith(
            () => ThemeSettingsNotifier.withInitial(props),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Immediately after override, the provider's state must be the
      // pre-loaded value — no async loadPersisted() in between.
      expect(container.read(themeSettingsProvider), props);
    });

    testWidgets(
      'pre-loaded theme is visible on the first frame (no default flash)',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        // Seed with a dark theme and a pink seed.
        const pink = 0xFFFF7299;
        const props = ThemeProps(
          themeMode: ThemeMode.dark,
          primaryColor: pink,
          primaryColors: [pink],
          schemeVariant: 'vibrant',
          pureBlack: false,
          textScaleFactor: 1.0,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              themeSettingsProvider.overrideWith(
                () => ThemeSettingsNotifier.withInitial(props),
              ),
            ],
            child: MaterialApp(
              home: Consumer(
                builder: (context, ref, _) {
                  final loaded = ref.watch(themeSettingsProvider);
                  final isDark = switch (loaded.themeMode) {
                    ThemeMode.dark => true,
                    ThemeMode.light => false,
                    ThemeMode.system =>
                      MediaQuery.platformBrightnessOf(context) ==
                              Brightness.dark
                          ? true
                          : false,
                  };
                  final data = isDark
                      ? darkThemeFor(loaded)
                      : lightThemeFor(loaded);
                  return Theme(
                    data: data,
                    child: const Scaffold(body: _PrimaryProbe()),
                  );
                },
              ),
            ),
          ),
        );

        // Don't pump any further frames — the first frame must already
        // reflect the pre-loaded dark theme with the pink seed.
        expect(
          Theme.of(tester.element(find.byType(_PrimaryProbe))).brightness,
          Brightness.dark,
          reason:
              'First frame must use the pre-loaded dark theme, not the '
              'brand default.',
        );

        // The accent (primary) must be derived from the pink seed, not
        // the brand teal — proves the color preload took effect. Compare
        // against the dark scheme (themeMode is dark) and the default
        // teal: light/dark schemes produce different primaries for the
        // same seed, so use the same brightness as the rendered widget.
        final defaultPink = darkThemeFor(
          const ThemeProps(
            themeMode: ThemeMode.dark,
            primaryColor: pink,
            primaryColors: [pink],
            schemeVariant: 'vibrant',
            pureBlack: false,
            textScaleFactor: 1.0,
          ),
        ).colorScheme.primary;
        final defaultTeal = darkThemeFor(ThemeProps.defaults())
            .colorScheme
            .primary;
        final observedPrimary = Theme.of(
          tester.element(find.byType(_PrimaryProbe)),
        ).colorScheme.primary;
        expect(
          observedPrimary,
          isNot(equals(defaultTeal)),
          reason: 'Pre-loaded seed must override the default teal.',
        );
        expect(observedPrimary, defaultPink);
      },
    );

    test('default constructor still returns ThemeProps.defaults()', () {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // No override — the default constructor should win.
      expect(container.read(themeSettingsProvider), ThemeProps.defaults());
    });

    test('ThemeProps.fromJson round-trips the saved shape', () {
      // The shape main() pre-loads: this is exactly what JSON lookups in
      // SharedPreferences produce.
      final json = {
        'themeMode': 'dark',
        'primaryColor': 0xFFFF7299,
        'primaryColors': [0xFFFF7299],
        'schemeVariant': 'neutral',
        'pureBlack': true,
        'textScaleFactor': 1.2,
      };
      final props = ThemeProps.fromJson(json);
      expect(props.themeMode, ThemeMode.dark);
      expect(props.primaryColor, 0xFFFF7299);
      expect(props.primaryColors, [0xFFFF7299]);
      expect(props.schemeVariant, 'neutral');
      expect(props.pureBlack, isTrue);
      expect(props.textScaleFactor, 1.2);
    });

    test('ThemeProps equality is by value', () {
      const a = ThemeProps(
        themeMode: ThemeMode.dark,
        primaryColor: 0xFFFF7299,
        primaryColors: [0xFFFF7299],
        schemeVariant: 'vibrant',
        pureBlack: false,
        textScaleFactor: 1.0,
      );
      const b = ThemeProps(
        themeMode: ThemeMode.dark,
        primaryColor: 0xFFFF7299,
        primaryColors: [0xFFFF7299],
        schemeVariant: 'vibrant',
        pureBlack: false,
        textScaleFactor: 1.0,
      );
      expect(a, b);
    });

    test('JSON decoding of corrupt theme_settings throws (main() catches)',
        () {
      // main() catches JSON parse errors and falls through to legacy
      // migration. We mirror that contract here: any non-JSON blob
      // should throw a FormatException at jsonDecode time.
      final raw = '{ not json';
      Object? caught;
      try {
        jsonDecode(raw);
      } catch (e) {
        caught = e;
      }
      expect(caught, isA<FormatException>());
    });
  });
}

class _PrimaryProbe extends StatelessWidget {
  const _PrimaryProbe();

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Text('primary=$primary');
  }
}
