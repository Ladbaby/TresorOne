import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/providers/window_visible_provider.dart';

import 'package:tresor_one/widgets/custom_window_title_bar.dart';

void main() {
  testWidgets('caption close marks window hidden even without native blur', (
    tester,
  ) async {
    const channel = MethodChannel('window_manager');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (call) async => call.method == 'isMaximized' ? false : null,
        );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: CustomWindowTitleBar())),
      ),
    );
    await tester.pump();
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    expect(container.read(windowVisibleProvider), isFalse);
    expect(container.read(windowActiveProvider), isFalse);
  });
  testWidgets('CustomWindowTitleBar renders without throwing', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Column(children: const [CustomWindowTitleBar()]),
          ),
        ),
      ),
    );
    expect(find.byType(CustomWindowTitleBar), findsOneWidget);
  });
}
