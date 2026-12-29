import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tresor_one/core/fonts.dart';
import 'package:tresor_one/core/theme.dart';
import 'package:tresor_one/models/theme_props.dart';
import 'package:tresor_one/providers/theme_settings_provider.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'theme change propagates to descendants via builder Theme wrapper',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      late ThemeMode observedMode;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                return Consumer(
                  builder: (context, ref, _) {
                    final props = ref.watch(themeSettingsProvider);
                    observedMode = props.themeMode;
                    final isDark = switch (props.themeMode) {
                      ThemeMode.dark => true,
                      ThemeMode.light => false,
                      ThemeMode.system =>
                        MediaQuery.platformBrightnessOf(context) ==
                                Brightness.dark
                            ? true
                            : false,
                    };
                    final data = isDark
                        ? darkThemeFor(props)
                        : lightThemeFor(props);
                    return Theme(
                      data: data,
                      child: const Scaffold(body: _BrightnessProbe()),
                    );
                  },
                );
              },
            ),
          ),
        ),
      );

      expect(
        Theme.of(tester.element(find.byType(_BrightnessProbe))).brightness,
        lightThemeFor(ThemeProps.defaults()).brightness,
      );
      expect(observedMode, ThemeMode.system);

      await container
          .read(themeSettingsProvider.notifier)
          .setThemeMode(ThemeMode.dark);
      await tester.pump();

      expect(observedMode, ThemeMode.dark);
      expect(
        Theme.of(tester.element(find.byType(_BrightnessProbe))).brightness,
        darkThemeFor(ThemeProps.defaults()).brightness,
      );

      await container
          .read(themeSettingsProvider.notifier)
          .setThemeMode(ThemeMode.light);
      await tester.pump();

      expect(observedMode, ThemeMode.light);
      expect(
        Theme.of(tester.element(find.byType(_BrightnessProbe))).brightness,
        lightThemeFor(ThemeProps.defaults()).brightness,
      );
    },
  );

  test('themes pin one Simplified Chinese fallback stack', () {
    // Windows is where the system fallback chain mixes Japanese faces into
    // Chinese text; every text style must name a single CJK family stack.
    final theme = lightThemeFor(
      ThemeProps.defaults(),
      platform: TargetPlatform.windows,
    );
    for (final style in <TextStyle?>[
      theme.textTheme.bodyMedium,
      theme.textTheme.titleMedium,
      theme.textTheme.labelSmall,
    ]) {
      expect(style?.fontFamily, 'Segoe UI');
      expect(style?.fontFamilyFallback, uiFontFamilyFallback);
      expect(style?.fontFamilyFallback?.first, 'Microsoft YaHei UI');
    }
    // The mono stack keeps CJK out of Japanese faces too.
    expect(kMonoFontFamilyFallback, contains('Microsoft YaHei UI'));
  });

  testWidgets('changing accent seed regenerates the Material ColorScheme', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              return Consumer(
                builder: (context, ref, _) {
                  final props = ref.watch(themeSettingsProvider);
                  final mode = props.themeMode;
                  final isDark = switch (mode) {
                    ThemeMode.dark => true,
                    ThemeMode.light => false,
                    ThemeMode.system =>
                      MediaQuery.platformBrightnessOf(context) ==
                              Brightness.dark
                          ? true
                          : false,
                  };
                  final data = isDark
                      ? darkThemeFor(props)
                      : lightThemeFor(props);
                  return Theme(
                    data: data,
                    child: const Scaffold(body: _PrimaryProbe()),
                  );
                },
              );
            },
          ),
        ),
      ),
    );

    // Default seed is the brand teal.
    final tealPrimary = Theme.of(
      tester.element(find.byType(_PrimaryProbe)),
    ).colorScheme.primary;
    expect(
      tealPrimary,
      lightThemeFor(ThemeProps.defaults()).colorScheme.primary,
    );

    // Switch to a pink seed and confirm the scheme regenerates.
    const pink = Color(0xFFFF7299);
    await container
        .read(themeSettingsProvider.notifier)
        .setPrimaryColor(pink.toARGB32());
    await tester.pump();

    final pinkPrimary = Theme.of(
      tester.element(find.byType(_PrimaryProbe)),
    ).colorScheme.primary;
    expect(
      pinkPrimary,
      isNot(equals(tealPrimary)),
      reason: 'Picking a different seed must change the Material primary',
    );
  });

  testWidgets('pure black mode sets surface to Colors.black', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    late Color observedSurface;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              return Consumer(
                builder: (context, ref, _) {
                  final props = ref.watch(themeSettingsProvider);
                  // Force dark mode for pure black test
                  final darkProps = props.copyWith(themeMode: ThemeMode.dark);
                  final data = darkThemeFor(darkProps);
                  observedSurface = data.colorScheme.surface;
                  return Theme(
                    data: data,
                    child: const Scaffold(body: _SurfaceProbe()),
                  );
                },
              );
            },
          ),
        ),
      ),
    );

    // Default: pureBlack=false, surface is not black
    expect(observedSurface, isNot(Colors.black));

    // Enable pure black
    await container.read(themeSettingsProvider.notifier).setPureBlack(true);
    await tester.pump();

    expect(observedSurface, Colors.black);
  });

  testWidgets('pure black toggle is a no-op when active theme is light', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    late Color observedSurface;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              return Consumer(
                builder: (context, ref, _) {
                  final props = ref.watch(themeSettingsProvider);
                  // Force light mode
                  final lightProps = props.copyWith(themeMode: ThemeMode.light);
                  final data = lightThemeFor(lightProps);
                  observedSurface = data.colorScheme.surface;
                  return Theme(
                    data: data,
                    child: const Scaffold(body: _SurfaceProbe()),
                  );
                },
              );
            },
          ),
        ),
      ),
    );

    final baselineSurface = observedSurface;
    expect(baselineSurface, isNot(Colors.black));

    // Enable pure black while in light mode — surface must stay unchanged.
    await container.read(themeSettingsProvider.notifier).setPureBlack(true);
    await tester.pump();

    expect(
      observedSurface,
      baselineSurface,
      reason: 'Pure black must not recolor the light theme; it is dark-only.',
    );

    // Sanity check: the preference is persisted, so it will take effect
    // the next time the user switches to a dark theme (verified by the
    // existing 'pure black mode sets surface to Colors.black' test).
    expect(container.read(themeSettingsProvider).pureBlack, isTrue);
  });

  test('scheme variant persists and restores', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);

    // `tonal_spot` is the Material 3 default and the app's default: `vibrant`
    // pushes container roles far off the neutral axis, which is what turned the
    // seed teal into a neon `#00FEE5` FAB and card surface.
    expect(container.read(themeSettingsProvider).schemeVariant, 'tonal_spot');

    await container
        .read(themeSettingsProvider.notifier)
        .setSchemeVariant('neutral');
    expect(container.read(themeSettingsProvider).schemeVariant, 'neutral');

    // New container simulates a relaunch — should restore the variant.
    final container2 = ProviderContainer();
    addTearDown(container2.dispose);
    await container2.read(themeSettingsProvider.notifier).loadPersisted();
    expect(container2.read(themeSettingsProvider).schemeVariant, 'neutral');
  });

  test('accent seed round-trips through SharedPreferences', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(
      container.read(themeSettingsProvider).primaryColor,
      isNull,
      reason: 'Default primaryColor should be null (brand default)',
    );

    const pink = Color(0xFFFF7299);
    await container
        .read(themeSettingsProvider.notifier)
        .setPrimaryColor(pink.toARGB32());
    expect(container.read(themeSettingsProvider).primaryColor, pink.toARGB32());

    // New container simulates a relaunch — should restore the pink seed.
    final container2 = ProviderContainer();
    addTearDown(container2.dispose);
    await container2.read(themeSettingsProvider.notifier).loadPersisted();
    expect(
      container2.read(themeSettingsProvider).primaryColor,
      pink.toARGB32(),
    );
  });

  test('text scale factor persists and restores', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(themeSettingsProvider).textScaleFactor, 1.0);

    await container
        .read(themeSettingsProvider.notifier)
        .setTextScaleFactor(1.2);
    expect(container.read(themeSettingsProvider).textScaleFactor, 1.2);

    final container2 = ProviderContainer();
    addTearDown(container2.dispose);
    await container2.read(themeSettingsProvider.notifier).loadPersisted();
    expect(container2.read(themeSettingsProvider).textScaleFactor, 1.2);
  });

  testWidgets('accentSurface is a legible tint, never a saturated block', (
    tester,
  ) async {
    // [context.accentSurface] is the background for accent-tinted cards and
    // chips; [context.onAccentSurface] is the text painted on it. Both must be
    // safe under every [DynamicSchemeVariant], including `vibrant` — the app
    // default, whose generated `primaryContainer` for the Tresor teal is
    // `#00FEE5`, an eye-searing cyan-green that white text cannot sit on. That
    // is why the surface is blended here rather than read from the scheme.
    final lightScheme = lightThemeFor(ThemeProps.defaults()).colorScheme;
    final darkScheme = darkThemeFor(ThemeProps.defaults()).colorScheme;

    double contrast(Color a, Color b) {
      final la = a.computeLuminance();
      final lb = b.computeLuminance();
      final hi = la > lb ? la : lb;
      final lo = la > lb ? lb : la;
      return (hi + 0.05) / (lo + 0.05);
    }

    // The blend is a *tint of the surrounding surface*, so it must stay far
    // from both extremes: not the near-white scaffold, and not the raw accent.
    Color surfaceFor(ColorScheme scheme) => Color.alphaBlend(
      scheme.primary.withValues(
        alpha: scheme.brightness == Brightness.dark ? 0.16 : 0.06,
      ),
      scheme.surfaceContainerHighest,
    );

    for (final scheme in [lightScheme, darkScheme]) {
      final surface = surfaceFor(scheme);
      final label = scheme.brightness == Brightness.dark ? 'dark' : 'light';

      // WCAG AA for normal text. This is the regression the vibrant variant
      // introduced: the old `onPrimaryContainer` over `primaryContainer`
      // pairing looked fine in the abstract but produced a neon block.
      expect(
        contrast(surface, scheme.primary),
        greaterThanOrEqualTo(4.5),
        reason:
            'In $label mode the accent surface must keep accent-coloured '
            'label text at WCAG AA (4.5:1).',
      );

      // And it must remain recognisably a tint rather than collapsing into
      // the neutral surface or reproducing the accent itself.
      expect(surface, isNot(equals(scheme.surfaceContainerHighest)));
      expect(surface, isNot(equals(scheme.primary)));
      expect(
        surface,
        isNot(equals(scheme.primaryContainer)),
        reason:
            'The generated primaryContainer is exactly what produced the '
            'neon surface under the vibrant variant.',
      );
    }

    // The extension must surface the blended values to widgets rather than
    // shadowing the scheme.
    await tester.pumpWidget(
      MaterialApp(
        theme: lightThemeFor(ThemeProps.defaults()),
        darkTheme: darkThemeFor(ThemeProps.defaults()),
        themeMode: ThemeMode.dark,
        home: Builder(
          builder: (context) {
            expect(context.accent, darkScheme.primary);
            expect(context.accentSurface, surfaceFor(darkScheme));
            expect(context.onAccentSurface, darkScheme.primary);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
  });
}

class _BrightnessProbe extends StatelessWidget {
  const _BrightnessProbe();

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Text('brightness=$brightness');
  }
}

class _PrimaryProbe extends StatelessWidget {
  const _PrimaryProbe();

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Text('primary=$primary');
  }
}

class _SurfaceProbe extends StatelessWidget {
  const _SurfaceProbe();

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return Text('surface=$surface');
  }
}
