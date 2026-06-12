import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/theme.dart';
import 'models/alias.dart';
import 'models/downstream.dart';
import 'models/rule.dart';
import 'providers/connection_provider.dart';
import 'providers/local_mode_provider.dart';
import 'providers/theme_provider.dart';
import 'screens/about/about_screen.dart';
import 'screens/aliases/alias_form.dart';
import 'screens/aliases/alias_list.dart';
import 'screens/connect_screen.dart';
import 'screens/dashboard_home.dart';
import 'screens/dashboard_screen.dart';
import 'screens/downstreams/downstream_form.dart';
import 'screens/downstreams/downstream_list.dart';
import 'screens/logs/log_viewer.dart';
import 'screens/plugins/plugin_list.dart';
import 'screens/rules/rule_form.dart';
import 'screens/rules/rule_list.dart';
import 'screens/settings/settings_screen.dart';

/// App router configuration with auth redirect.
final GoRouter appRouter = GoRouter(
  initialLocation: '/connect',
  redirect: (context, state) {
    // Check if already on the target page to avoid redirect loop
    if (state.uri.path == '/connect' ||
        state.uri.path == '/dashboard' ||
        state.uri.path == '/home') {
      return null;
    }

    final ref = ProviderScope.containerOf(context);
    final connState = ref.read(connectionNotifierProvider);
    final localState = ref.read(localModeNotifierProvider);

    // Connected to remote OR local daemon is running — allow access
    if (connState.isConnected || localState.isRunning) {
      return null;
    }

    // If not connected and trying to access a protected route, go to connect
    if (state.uri.path != '/connect') {
      return '/connect';
    }

    return null;
  },
  routes: [
    GoRoute(
      path: '/connect',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const ConnectScreen(), key: state.pageKey),
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return const DashboardScreen();
      },
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/home',
              pageBuilder: (context, state) => NoTransitionPage(
                child: const DashboardHome(),
                key: state.pageKey,
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/downstreams',
              pageBuilder: (context, state) => NoTransitionPage(
                child: const DownstreamListScreen(),
                key: state.pageKey,
              ),
              routes: [
                GoRoute(
                  path: 'new',
                  pageBuilder: (context, state) => NoTransitionPage(
                    child: const DownstreamFormScreen(),
                    key: state.pageKey,
                  ),
                ),
                GoRoute(
                  path: ':id',
                  pageBuilder: (context, state) => NoTransitionPage(
                    child: DownstreamFormScreen(
                      existing:
                          state.extra as Downstream? ??
                          Downstream(
                            id: state.pathParameters['id']!,
                            name: '',
                            baseUrl: '',
                            apiFormats: const [],
                            outputModelIds: const [],
                            createdAt: DateTime.now(),
                          ),
                    ),
                    key: state.pageKey,
                  ),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/aliases',
              pageBuilder: (context, state) => NoTransitionPage(
                child: const AliasListScreen(),
                key: state.pageKey,
              ),
              routes: [
                GoRoute(
                  path: 'new',
                  pageBuilder: (context, state) => NoTransitionPage(
                    child: const AliasFormScreen(),
                    key: state.pageKey,
                  ),
                ),
                GoRoute(
                  path: ':id',
                  pageBuilder: (context, state) => NoTransitionPage(
                    child: AliasFormScreen(
                      existing:
                          state.extra as Alias? ??
                          Alias(
                            id: state.pathParameters['id']!,
                            inputModelId: '',
                            downstreamId: '',
                            outputModelId: '',
                            isActive: false,
                            isRegex: false,
                            groupOrder: 0,
                            createdAt: DateTime.now(),
                          ),
                    ),
                    key: state.pageKey,
                  ),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/rules',
              pageBuilder: (context, state) => NoTransitionPage(
                child: const RuleListScreen(),
                key: state.pageKey,
              ),
              routes: [
                GoRoute(
                  path: 'new',
                  pageBuilder: (context, state) => NoTransitionPage(
                    child: const RuleFormScreen(),
                    key: state.pageKey,
                  ),
                ),
                GoRoute(
                  path: ':id',
                  pageBuilder: (context, state) => NoTransitionPage(
                    child: RuleFormScreen(
                      existing:
                          state.extra as Rule? ??
                          Rule(
                            id: state.pathParameters['id']!,
                            name: '',
                            patternPath: '',
                            pipelineConfig: '[]',
                            isEnabled: true,
                            createdAt: DateTime.now(),
                          ),
                    ),
                    key: state.pageKey,
                  ),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/plugins',
              pageBuilder: (context, state) => NoTransitionPage(
                child: const PluginListScreen(),
                key: state.pageKey,
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/logs',
              pageBuilder: (context, state) => NoTransitionPage(
                child: const LogViewer(),
                key: state.pageKey,
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/settings',
              pageBuilder: (context, state) => NoTransitionPage(
                child: const SettingsScreen(),
                key: state.pageKey,
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/about',
              pageBuilder: (context, state) => NoTransitionPage(
                child: const AboutScreen(),
                key: state.pageKey,
              ),
            ),
          ],
        ),
      ],
    ),
  ],
  errorBuilder: (context, state) => Scaffold(
    appBar: AppBar(title: const Text('Not Found')),
    body: const Center(child: Text('Page not found')),
  ),
);

/// Root widget: auth gate + mode selector
class TresorApp extends ConsumerWidget {
  const TresorApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      routerConfig: appRouter,
      debugShowCheckedModeBanner: false,
      title: 'TresorOne',
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: themeMode,
    );
  }
}
