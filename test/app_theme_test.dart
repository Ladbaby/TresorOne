import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tresor_one/core/theme.dart';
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
                // child with a Theme widget that resolves from themeModeProvider.
                return Consumer(
                  builder: (context, ref, _) {
                    final mode = ref.watch(themeModeProvider);
                    observedMode = mode;
                    final data = switch (mode) {
                      ThemeMode.dark => darkTheme,
                      ThemeMode.light => lightTheme,
                      ThemeMode.system =>
                        MediaQuery.platformBrightnessOf(context) ==
                                Brightness.dark
                            ? darkTheme
                            : lightTheme,
                    };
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
        lightTheme.brightness,
      );
      expect(observedMode, ThemeMode.system);

      await container
          .read(themeModeProvider.notifier)
          .setThemeMode(ThemeMode.dark);
      await tester.pump();

      expect(observedMode, ThemeMode.dark);
      expect(
        Theme.of(tester.element(find.byType(_BrightnessProbe))).brightness,
        darkTheme.brightness,
      );

      await container
          .read(themeModeProvider.notifier)
          .setThemeMode(ThemeMode.light);
      await tester.pump();

      expect(observedMode, ThemeMode.light);
      expect(
        Theme.of(tester.element(find.byType(_BrightnessProbe))).brightness,
        lightTheme.brightness,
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
