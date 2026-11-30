import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants.dart';
import '../../providers/connection_provider.dart';
import '../../core/brand_colors.dart';
import '../../core/theme.dart' show AccentContext;
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n.dart';

/// About screen showing app version, build info, and links to Tresor.
class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final connection = ref.watch(connectionNotifierProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navAbout),
        automaticallyImplyLeading: true,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // App logo
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: tresorAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Image.asset(
                  'assets/images/logo_TresorOne.png',
                  width: 48,
                  height: 48,
                ),
              ),
              const SizedBox(height: 24),

              // App title — follows the user's chosen accent.
              Text(
                l10n.appTitle,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: context.accent,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),

              // Version — set via --dart-define=APP_VERSION=... at build time.
              Text(
                l10n.aboutVersion(
                  const String.fromEnvironment(
                    'APP_VERSION',
                    defaultValue: '0.4.5',
                  ),
                ),
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurface.withOpacity(0.6),
                ),
              ),
              const SizedBox(height: 8),

              // Tagline
              Text(
                l10n.aboutTagline,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurface.withOpacity(0.5),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),

              // Daemon metadata comes from the active connection's /api/version,
              // never from the local binary sidecar or the latest release.
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.aboutConnectedDaemon,
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 12),
                      if (!connection.isConnected)
                        Text(l10n.aboutNoDaemonConnected)
                      else ...[
                        _infoRow(
                          l10n.aboutEndpointLabel,
                          connection.config.baseUrl,
                          theme,
                        ),
                        const SizedBox(height: 8),
                        _infoRow(
                          l10n.aboutDaemonVersionLabel,
                          _reportedValue(
                            connection.daemonVersion.version,
                            l10n,
                          ),
                          theme,
                        ),
                        const SizedBox(height: 8),
                        _infoRow(
                          l10n.aboutDaemonBuildTimeLabel,
                          _reportedValue(
                            connection.daemonVersion.buildTime,
                            l10n,
                          ),
                          theme,
                        ),
                        // Dialects are display-only: a provider whose dialect
                        // is missing fails at request time, and naming the
                        // available set is what makes that diagnosable.
                        if (connection
                            .daemonVersion
                            .wireAdapters
                            .isNotEmpty) ...[
                          const SizedBox(height: 8),
                          _infoRow(
                            l10n.aboutProviderDialectsLabel,
                            connection.daemonVersion.wireAdapters.join(', '),
                            theme,
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Build info card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.aboutBuildInformation,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _infoRow(
                        l10n.aboutSdkLabel,
                        'Dart 3.12 / Flutter 3.27',
                        theme,
                      ),
                      const SizedBox(height: 8),
                      _infoRow(
                        l10n.aboutStateManagementLabel,
                        'Riverpod 2.5',
                        theme,
                      ),
                      const SizedBox(height: 8),
                      _infoRow(l10n.aboutRoutingLabel, 'go_router 14.2', theme),
                      const SizedBox(height: 8),
                      _infoRow('Material Design', '3', theme),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Links card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.aboutLinks,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _linkRow(
                        context,
                        l10n.aboutTresorGithub,
                        Constants.githubReleases,
                      ),
                      const SizedBox(height: 8),
                      _linkRow(
                        context,
                        l10n.aboutTresorOneGithub,
                        'https://github.com/Ladbaby/TresorOne',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // License
              Text(
                l10n.aboutLicenseNotice,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withOpacity(0.4),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _reportedValue(String? value, AppLocalizations l10n) =>
      value == null || value.trim().isEmpty
      ? l10n.aboutUnknownUnavailable
      : value;

  Widget _infoRow(String label, String value, ThemeData theme) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurface.withOpacity(0.7),
            ),
          ),
        ),
      ],
    );
  }

  Widget _linkRow(BuildContext context, String label, String url) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: () async {
        if (await canLaunchUrl(Uri.parse(url))) {
          await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
        }
      },
      child: Row(
        children: [
          Icon(Icons.link, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.primary,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
