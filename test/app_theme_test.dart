import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

    expect(container.read(themeSettingsProvider).schemeVariant, 'vibrant');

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

  testWidgets(
    'accentSurface is darker than accent in dark mode and lighter in light '
    'mode',
    (tester) async {
      // [context.accentSurface] is what dark-mode cards/chips paint as
      // their background. The bare [context.accent] (`colorScheme.primary`)
      // is a bright, saturated seed color in both modes — using it as a
      // background paints neon stickers over a dark surface. This test
      // pins the contract: primaryContainer is darker than primary in
      // dark mode (so it reads as a tinted surface, not a neon pill) and
      // lighter than primary in light mode (so it still reads as a tinted
      // surface against the bright scaffold). Without this guarantee the
      // activated alias card / API-formats chip regression can silently
      // come back.
      final lightScheme = lightThemeFor(ThemeProps.defaults()).colorScheme;
      final darkScheme = darkThemeFor(ThemeProps.defaults()).colorScheme;

      // In light mode primary is the saturated seed; primaryContainer
      // is the tinted surface, which Material 3 generates as a lighter
      // tone so it still reads as a tinted surface against the bright
      // scaffold.
      expect(
        lightScheme.primaryContainer.computeLuminance(),
        greaterThan(lightScheme.primary.computeLuminance()),
        reason:
            'In light mode primaryContainer should be a lighter, '
            'desaturated tint of the seed than primary.',
      );

      // In dark mode the seed primary is bright; the primaryContainer
      // surface must be noticeably darker so it reads as a tinted
      // surface rather than a neon pill against the dark scaffold.
      expect(
        darkScheme.primaryContainer.computeLuminance(),
        lessThan(darkScheme.primary.computeLuminance()),
        reason:
            'In dark mode primaryContainer must be darker than primary '
            'so activated cards/chips don\'t render as bright neon pills.',
      );

      // onPrimaryContainer must be lighter than primaryContainer in
      // dark mode (and darker in light mode) so label text stays
      // legible against the new background.
      expect(
        darkScheme.onPrimaryContainer.computeLuminance(),
        greaterThan(darkScheme.primaryContainer.computeLuminance()),
        reason:
            'In dark mode onPrimaryContainer must be lighter than '
            'primaryContainer so label text stays legible.',
      );
      expect(
        lightScheme.onPrimaryContainer.computeLuminance(),
        lessThan(lightScheme.primaryContainer.computeLuminance()),
        reason:
            'In light mode onPrimaryContainer must be darker than '
            'primaryContainer so label text stays legible.',
      );

      // And the BuildContext extension must actually surface those
      // values to widgets, not just shadow the constant.
      await tester.pumpWidget(
        MaterialApp(
          theme: lightThemeFor(ThemeProps.defaults()),
          darkTheme: darkThemeFor(ThemeProps.defaults()),
          themeMode: ThemeMode.dark,
          home: Builder(
            builder: (context) {
              expect(context.accent, darkScheme.primary);
              expect(context.accentSurface, darkScheme.primaryContainer);
              expect(context.onAccentSurface, darkScheme.onPrimaryContainer);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
    },
  );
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
