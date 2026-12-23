import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:window_manager/window_manager.dart';

import 'core/platform.dart';
import 'core/theme.dart';
import 'l10n/app_localizations.dart';
import 'l10n/l10n.dart';
import 'models/alias_template.dart';
import 'models/rule.dart';
import 'providers/connection_provider.dart';
import 'providers/locale_settings_provider.dart';
import 'providers/local_mode_provider.dart';
import 'providers/theme_settings_provider.dart';
import 'utils/default_tab.dart';
import 'screens/about/about_screen.dart';
import 'screens/aliases/alias_form.dart';
import 'screens/aliases/alias_list.dart';
import 'screens/connect_screen.dart';
import 'screens/dashboard/stats_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/downstreams/downstream_list.dart';
import 'screens/logs/log_inspect_screen.dart';
import 'screens/logs/log_viewer.dart';
import 'screens/rules/rule_form.dart';
import 'screens/rules/rule_list.dart';
import 'screens/settings/client_profiles_page.dart';
import 'screens/settings/settings_screen.dart';
import 'screens/settings/settings_pages.dart';
import 'screens/settings/skills_page.dart';
import 'screens/settings/mcp_servers_page.dart';

/// Build a [CustomTransitionPage] that fades its child into view. Used
/// for the dashboard's tab branches so switching tabs cross-fades rather
/// than sliding (which would feel jarring since all branches stay mounted
/// in the [StatefulShellRoute.indexedStack]).
CustomTransitionPage<T> _fadeTabPage<T>(
  BuildContext context,
  GoRouterState state,
  Widget child,
) {
  return CustomTransitionPage<T>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 220),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      return FadeTransition(opacity: animation, child: child);
    },
  );
}

/// Build a [CustomTransitionPage] that slides its child in from the right
/// and slides the outgoing page to the left (a horizontal push). Used for
/// the dashboard's sub-routes (form screens) so opening a form feels like
/// drilling down into a detail page, while popping back slides in
/// reverse. Mirrors the upstream web admin's modal animation.
CustomTransitionPage<T> _slideSubRoutePage<T>(
  BuildContext context,
  GoRouterState state,
  Widget child,
) {
  return CustomTransitionPage<T>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 240),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      // The incoming page enters from the right; the outgoing page exits
      // to the left (driven by `secondaryAnimation`). Both use a smooth
      // easing curve so the motion reads as one continuous gesture.
      final incoming = Tween<Offset>(
        begin: const Offset(1, 0),
        end: Offset.zero,
      ).chain(CurveTween(curve: Curves.easeOutCubic)).animate(animation);
      final outgoing =
          Tween<Offset>(begin: Offset.zero, end: const Offset(-0.25, 0))
              .chain(CurveTween(curve: Curves.easeOutCubic))
              .animate(secondaryAnimation);
      return SlideTransition(
        position: outgoing,
        child: SlideTransition(position: incoming, child: child),
      );
    },
  );
}

/// Build a [CustomTransitionPage] that scales+fades its child into view
/// from the bottom — the Material fullscreen-dialog transition. Used for
/// the Log Inspect overlay so opening it feels like a modal sheet rather
/// than a horizontal page push.
CustomTransitionPage<T> _fullscreenDialogPage<T>(
  BuildContext context,
  GoRouterState state,
  Widget child,
) {
  return CustomTransitionPage<T>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 240),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.92, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// App router configuration with auth redirect.
final GoRouter appRouter = GoRouter(
  initialLocation: '/connect',
  redirect: (context, state) {
    final path = state.uri.path;

    // For connect, check if we should redirect to dashboard
    if (path == '/connect') {
      final ref = ProviderScope.containerOf(context);
      final connState = ref.read(connectionNotifierProvider);
      final localState = ref.read(localModeNotifierProvider);
      if (connState.isConnected || localState.isRunning) {
        // The user's Default Tab decides the landing tab; fall back to the
        // dashboard only when nothing is stored.
        return cachedDefaultTabPath;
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
    // Log inspect overlay — top-level so it can stack on any tab.
    GoRoute(
      path: '/logs/inspect/:id',
      pageBuilder: (context, state) {
        final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
        return _fullscreenDialogPage(
          context,
          state,
          LogInspectScreen(logId: id),
        );
      },
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return DashboardScreen(navigationShell: navigationShell);
      },
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/dashboard',
              pageBuilder: (context, state) =>
                  _fadeTabPage(context, state, const StatsScreen()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/downstreams',
              pageBuilder: (context, state) =>
                  _fadeTabPage(context, state, const DownstreamListScreen()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/aliases',
              pageBuilder: (context, state) =>
                  _fadeTabPage(context, state, const AliasListScreen()),
              routes: [
                GoRoute(
                  path: 'new',
                  pageBuilder: (context, state) {
                    // If ?inputModel=<id> is present, the form is in
                    // "add to existing group" mode: the input model id
                    // is pre-filled and locked. A template card's
                    // "Edit first" passes the resolved template instead,
                    // filling the whole group in.
                    final prefilled = state.uri.queryParameters['inputModel'];
                    final extra = state.extra;
                    return _slideSubRoutePage(
                      context,
                      state,
                      AliasFormScreen(
                        prefilledInputModelId:
                            (prefilled != null && prefilled.isNotEmpty)
                            ? prefilled
                            : null,
                        template: extra is AliasTemplate ? extra : null,
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/rules',
              pageBuilder: (context, state) =>
                  _fadeTabPage(context, state, const RuleListScreen()),
              routes: [
                GoRoute(
                  path: 'new',
                  pageBuilder: (context, state) => _slideSubRoutePage(
                    context,
                    state,
                    const RuleFormScreen(),
                  ),
                ),
                GoRoute(
                  path: ':id',
                  pageBuilder: (context, state) => _slideSubRoutePage(
                    context,
                    state,
                    RuleFormScreen(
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
                  ),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/settings',
              pageBuilder: (context, state) =>
                  _fadeTabPage(context, state, const SettingsScreen()),
              routes: [
                // Settings sub-pages — pushed from SettingsScreen entries.
                GoRoute(
                  path: 'proxy-mode',
                  pageBuilder: (context, state) =>
                      _slideSubRoutePage(context, state, const ProxyModePage()),
                ),
                GoRoute(
                  path: 'api-keys',
                  pageBuilder: (context, state) => _slideSubRoutePage(
                    context,
                    state,
                    const ProxyApiKeysPage(),
                  ),
                ),
                GoRoute(
                  path: 'log-level',
                  pageBuilder: (context, state) =>
                      _slideSubRoutePage(context, state, const LogLevelPage()),
                ),
                GoRoute(
                  path: 'payload-capture',
                  pageBuilder: (context, state) => _slideSubRoutePage(
                    context,
                    state,
                    const PayloadCapturePage(),
                  ),
                ),
                GoRoute(
                  path: 'retry',
                  pageBuilder: (context, state) =>
                      _slideSubRoutePage(context, state, const RetryPage()),
                ),
                GoRoute(
                  path: 'admin-password',
                  pageBuilder: (context, state) => _slideSubRoutePage(
                    context,
                    state,
                    const AdminPasswordPage(),
                  ),
                ),
                GoRoute(
                  path: 'theme',
                  pageBuilder: (context, state) =>
                      _slideSubRoutePage(context, state, const ThemePage()),
                ),
                GoRoute(
                  path: 'haptic-feedback',
                  pageBuilder: (context, state) => _slideSubRoutePage(
                    context,
                    state,
                    const HapticFeedbackPage(),
                  ),
                ),
                GoRoute(
                  path: 'default-tab',
                  pageBuilder: (context, state) => _slideSubRoutePage(
                    context,
                    state,
                    const DefaultTabPage(),
                  ),
                ),
                // Merged settings groups — single list item per group,
                // each opens a page with the constituent controls.
                GoRoute(
                  path: 'basic-configuration',
                  pageBuilder: (context, state) => _slideSubRoutePage(
                    context,
                    state,
                    const BasicConfigurationPage(),
                  ),
                ),
                GoRoute(
                  path: 'authentication',
                  pageBuilder: (context, state) => _slideSubRoutePage(
                    context,
                    state,
                    const AuthenticationPage(),
                  ),
                ),
                GoRoute(
                  path: 'application',
                  pageBuilder: (context, state) => _slideSubRoutePage(
                    context,
                    state,
                    const ApplicationPage(),
                  ),
                ),
                GoRoute(
                  path: 'client-profiles',
                  pageBuilder: (context, state) => _slideSubRoutePage(
                    context,
                    state,
                    const ClientProfilesPage(),
                  ),
                ),
                GoRoute(
                  path: 'skills',
                  pageBuilder: (context, state) =>
                      _slideSubRoutePage(context, state, const SkillsPage()),
                ),
                GoRoute(
                  path: 'mcp-servers',
                  pageBuilder: (context, state) => _slideSubRoutePage(
                    context,
                    state,
                    const McpServersPage(),
                  ),
                ),
                GoRoute(
                  path: 'tresor-core',
                  pageBuilder: (context, state) => _slideSubRoutePage(
                    context,
                    state,
                    const TresorCorePage(),
                  ),
                ),
                // More section entries pushed from Settings on mobile.
                GoRoute(
                  path: 'logs',
                  pageBuilder: (context, state) =>
                      _slideSubRoutePage(context, state, const LogViewer()),
                ),
                GoRoute(
                  path: 'about',
                  pageBuilder: (context, state) =>
                      _slideSubRoutePage(context, state, const AboutScreen()),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/logs',
              pageBuilder: (context, state) =>
                  _fadeTabPage(context, state, const LogViewer()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/about',
              pageBuilder: (context, state) =>
                  _fadeTabPage(context, state, const AboutScreen()),
            ),
          ],
        ),
      ],
    ),
  ],
  errorBuilder: (context, state) => Scaffold(
    appBar: AppBar(title: Text(context.l10n.appNotFoundTitle)),
    body: Center(child: Text(context.l10n.appNotFoundBody)),
  ),
);

/// Root widget: auth gate + mode selector
///
/// StatelessWidget (NOT ConsumerWidget) — MaterialApp.router must never be
/// recreated. If TresorApp were a ConsumerWidget watching themeSettingsProvider,
/// every theme change would recreate MaterialApp.router, which destroys the
/// entire Navigator subtree (all route widgets, all ProviderScope descendants,
/// all navigationShell Navigators).
///
/// Theme changes are handled by passing a `builder:` to MaterialApp.router
/// that wraps the navigator's child with a `Theme` widget. MaterialApp.router
/// itself is constructed exactly once, so the navigator subtree is stable.
/// A Consumer inside the builder watches themeSettingsProvider, so only the
/// Theme wrapper rebuilds when the user changes theme — not the router.
/// `Theme.of(context)` in descendants (Scaffold/AppBar/Material/etc.) picks
/// up the closest Theme ancestor, which is now this injected one.
/// Text scaling is applied via a `MediaQuery` wrapper so all text widgets
/// (including non-theme widgets) respect the user's text scale preference.
class TresorApp extends StatelessWidget {
  const TresorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      routerConfig: appRouter,
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => context.l10n.appTitle,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) {
        return Consumer(
          builder: (context, ref, _) {
            final props = ref.watch(themeSettingsProvider);
            final language = ref.watch(localeSettingsProvider);
            final isDark = switch (props.themeMode) {
              ThemeMode.dark => true,
              ThemeMode.light => false,
              ThemeMode.system =>
                MediaQuery.platformBrightnessOf(context) == Brightness.dark,
            };
            final activeTheme = isDark
                ? darkThemeFor(props)
                : lightThemeFor(props);
            // Wrap the navigator subtree in a [DragToResizeArea] so the
            // user can drag the window border to resize. The platform
            // native title bar (and its built-in resize affordance) was
            // removed in main.dart via `setAsFrameless()` so our custom
            // [CustomWindowTitleBar] could render in its place; without
            // this overlay, the window has no drag-to-resize UX and the
            // OS pointer does not change shape at the border. We use
            // the default `resizeEdgeColor: Colors.transparent` (the OS
            // resize cursor is the only visual indicator) so the chrome
            // stays visually clean.
            //
            // We deliberately omit [ResizeEdge.top] from the enabled
            // edges so the 32px [CustomWindowTitleBar] stays a full
            // drag-to-move zone. Vertical resizing is still possible
            // via the bottom edge and the three corners, which is the
            // standard interaction for a frameless window with a
            // custom title bar.
            //
            // Desktop only: on iOS/Android the OS owns the window, there is
            // no native title bar to replace, and window_manager is not
            // implemented — the overlay would only swallow edge gestures
            // and throw MissingPluginException on the first drag.
            Widget themed = Theme(
              data: activeTheme,
              child: language.locale == null
                  ? child!
                  : Localizations.override(
                      context: context,
                      locale: language.locale,
                      child: child,
                    ),
            );
            if (isDesktopOS) {
              themed = DragToResizeArea(
                resizeEdgeSize: 6,
                enableResizeEdges: const [
                  ResizeEdge.bottom,
                  ResizeEdge.left,
                  ResizeEdge.right,
                  ResizeEdge.bottomLeft,
                  ResizeEdge.bottomRight,
                  ResizeEdge.topLeft,
                  ResizeEdge.topRight,
                ],
                child: themed,
              );
            }
            return MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(props.textScaleFactor)),
              child: themed,
            );
          },
        );
      },
    );
  }
}
