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
    final path = state.uri.path;

    // For home, always stay (no provider reads needed)
    if (path == '/home') return null;

    // For connect, check if we should redirect to home
    if (path == '/connect') {
      final ref = ProviderScope.containerOf(context);
      final connState = ref.read(connectionNotifierProvider);
      final localState = ref.read(localModeNotifierProvider);
      if (connState.isConnected || localState.isRunning) {
        return '/home';
      }
      return null;
    }

    // All other paths: check access
    final ref = ProviderScope.containerOf(context);
    final connState = ref.read(connectionNotifierProvider);
    final localState = ref.read(localModeNotifierProvider);

    if (connState.isConnected || localState.isRunning) {
      return null;
    }

    return '/connect';
  },
  routes: [
    GoRoute(
      path: '/connect',
      pageBuilder: (context, state) =>
          NoTransitionPage(child: const ConnectScreen(), key: state.pageKey),
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return DashboardScreen(navigationShell: navigationShell);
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
                  pageBuilder: (context, state) {
                    // If ?inputModel=<id> is present, the form is in
                    // "add to existing group" mode: the input model id
                    // is pre-filled and locked.
                    final prefilled = state.uri.queryParameters['inputModel'];
                    return NoTransitionPage(
                      child: AliasFormScreen(
                        prefilledInputModelId:
                            (prefilled != null && prefilled.isNotEmpty)
                            ? prefilled
                            : null,
                      ),
                      key: state.pageKey,
                    );
                  },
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
///
/// StatelessWidget (NOT ConsumerWidget) — MaterialApp.router must never be
/// recreated. If TresorApp were a ConsumerWidget watching themeModeProvider,
/// every theme change would recreate MaterialApp.router, which destroys the
/// entire Navigator subtree (all route widgets, all ProviderScope descendants,
/// all navigationShell Navigators).
///
/// Theme changes are handled by a Consumer wrapping MaterialApp.router with
/// a Theme widget, so MaterialApp.router is created once and stays stable.
class TresorApp extends StatelessWidget {
  const TresorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, _) {
        final themeMode = ref.watch(themeModeProvider);

        // Resolve the active theme data based on themeMode.
        // For system mode, detect platform brightness at build time.
        ThemeData activeTheme;
        if (themeMode == ThemeMode.dark) {
          activeTheme = darkTheme;
        } else if (themeMode == ThemeMode.light) {
          activeTheme = lightTheme;
        } else {
          activeTheme =
              WidgetsBinding.instance.platformDispatcher.platformBrightness ==
                  Brightness.dark
              ? darkTheme
              : lightTheme;
        }

        // Apply theme via Theme widget wrapper so MaterialApp.router
        // never needs to be recreated when themeMode changes.
        return Theme(
          data: activeTheme,
          child: MaterialApp.router(
            routerConfig: appRouter,
            debugShowCheckedModeBanner: false,
            title: 'TresorOne',
          ),
        );
      },
    );
  }
}
