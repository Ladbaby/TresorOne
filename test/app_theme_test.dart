import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tresor_one/core/theme.dart';
import 'package:tresor_one/providers/accent_seed_provider.dart';
import 'package:tresor_one/providers/theme_provider.dart';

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
                // Mimic the production wiring: builder wraps the navigator's
                // child with a Theme widget that resolves from themeModeProvider
                // and accentSeedProvider.
                return Consumer(
                  builder: (context, ref, _) {
                    final mode = ref.watch(themeModeProvider);
                    final seed = ref.watch(accentSeedProvider);
                    observedMode = mode;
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
                        ? darkThemeFor(seed)
                        : lightThemeFor(seed);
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
        lightThemeFor(tresorAccent).brightness,
      );
      expect(observedMode, ThemeMode.system);

      await container
          .read(themeModeProvider.notifier)
          .setThemeMode(ThemeMode.dark);
      await tester.pump();

      expect(observedMode, ThemeMode.dark);
      expect(
        Theme.of(tester.element(find.byType(_BrightnessProbe))).brightness,
        darkThemeFor(tresorAccent).brightness,
      );

      await container
          .read(themeModeProvider.notifier)
          .setThemeMode(ThemeMode.light);
      await tester.pump();

      expect(observedMode, ThemeMode.light);
      expect(
        Theme.of(tester.element(find.byType(_BrightnessProbe))).brightness,
        lightThemeFor(tresorAccent).brightness,
      );
    },
  );

  testWidgets('changing accent seed regenerates the Material ColorScheme', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    late Color observedSeed;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              return Consumer(
                builder: (context, ref, _) {
                  final mode = ref.watch(themeModeProvider);
                  final seed = ref.watch(accentSeedProvider);
                  observedSeed = seed;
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
                      ? darkThemeFor(seed)
                      : lightThemeFor(seed);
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
    expect(observedSeed, tresorAccent);
    final tealPrimary = Theme.of(
      tester.element(find.byType(_PrimaryProbe)),
    ).colorScheme.primary;
    expect(tealPrimary, lightThemeFor(tresorAccent).colorScheme.primary);

    // Switch to a pink seed and confirm the scheme regenerates.
    const pink = Color(0xFFFF7299);
    await container.read(accentSeedProvider.notifier).setAccent(pink);
    await tester.pump();

    expect(observedSeed, pink);
    final pinkPrimary = Theme.of(
      tester.element(find.byType(_PrimaryProbe)),
    ).colorScheme.primary;
    expect(pinkPrimary, lightThemeFor(pink).colorScheme.primary);
    expect(
      pinkPrimary,
      isNot(equals(tealPrimary)),
      reason: 'Picking a different seed must change the Material primary',
    );
  });

  test('accent seed round-trips through SharedPreferences', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(accentSeedProvider), tresorAccent);

    const pink = Color(0xFFFF7299);
    await container.read(accentSeedProvider.notifier).setAccent(pink);
    expect(container.read(accentSeedProvider), pink);

    // New container simulates a relaunch — should restore the pink seed.
    final container2 = ProviderContainer();
    addTearDown(container2.dispose);
    await container2.read(accentSeedProvider.notifier).loadPersisted();
    expect(container2.read(accentSeedProvider), pink);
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
