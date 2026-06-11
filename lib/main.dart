import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'providers/connection_provider.dart';
import 'providers/local_mode_provider.dart';
import 'providers/theme_provider.dart';

void main() {
  runApp(const ProviderScope(child: AppInitializer(child: TresorApp())));
}

/// Application widget that initializes providers on startup.
class AppInitializer extends ConsumerWidget {
  final Widget child;

  const AppInitializer({required this.child, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Load persisted connection config
    ref.read(connectionNotifierProvider.notifier).loadPersisted();
    // Load persisted theme preference
    ref.read(themeModeProvider.notifier).loadPersisted();
    // Check if local binary exists
    ref.read(localModeNotifierProvider.notifier).checkBinary();
    return child;
  }
}
