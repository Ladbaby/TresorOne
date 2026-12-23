import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../l10n/l10n.dart';
import '../models/client_profile.dart';
import '../models/downstream.dart';
import '../providers/alias_provider.dart';
import '../providers/client_profiles_provider.dart';
import '../providers/connection_provider.dart';
import '../providers/downstream_provider.dart';
import '../providers/get_started_provider.dart';

/// Which of the Dashboard's "Get started" steps are complete, derived purely
/// from live provider state.
///
/// Mirrors magpie's guide, which ticks each step from what is actually so
/// rather than from a stored checklist: nothing here needs a "mark done"
/// action, and undoing a setup un-ticks its step.
class GetStartedPlan {
  /// At least one enabled provider exposes a model.
  final bool sourceDone;

  /// Total models across enabled providers (shown when [sourceDone]).
  final int modelCount;

  /// At least one LLM App profile has been applied to this gateway.
  final bool appsDone;

  /// Whether the "Configure LLM Apps" step exists on this platform at all.
  /// Client profile auditing is desktop-only.
  final bool appsStepShown;

  /// At least one alias group exists. Never required to finish the guide.
  final bool aliasDone;

  /// Required steps complete / required steps on this platform.
  final int requiredDone;
  final int requiredTotal;

  /// Whether the card should be on screen right now.
  final bool visible;

  const GetStartedPlan({
    required this.sourceDone,
    required this.modelCount,
    required this.appsDone,
    required this.appsStepShown,
    required this.aliasDone,
    required this.requiredDone,
    required this.requiredTotal,
    required this.visible,
  });
}

/// Derives the guide's state from what the daemon and this machine already
/// know. Pure so the rules can be tested without a widget tree.
///
/// [downstreams] is `null` while the provider list has never loaded (loading
/// or error): the source step is then not done, so the guide stays visible
/// rather than vanishing on a slow or unreachable daemon.
///
/// [appsApplied] is the persisted client-profile snapshot's applied map —
/// deliberately not the audited overview, whose disk scan must not run just
/// because the Dashboard was opened. [serverIdentity] is the endpoint the guide
/// is rendering for; applied records written for a different gateway do not
/// tick the apps step (a profile applied to one server is not applied to
/// another).
@visibleForTesting
GetStartedPlan planGetStarted({
  required List<Downstream>? downstreams,
  required Map<String, ClientApplyRecord>? appsApplied,
  String? serverIdentity,
  required bool appsSupported,
  required bool hasAliasGroup,
  required bool hidden,
}) {
  var modelCount = 0;
  for (final d in downstreams ?? const <Downstream>[]) {
    if (!d.isEnabled) continue;
    modelCount += d.outputModelIds.length;
  }
  final sourceDone = modelCount > 0;
  final appliedForServer =
      appsApplied?.values.where(
        (r) => serverIdentity == null || r.endpoint == serverIdentity,
      ) ??
      const Iterable<ClientApplyRecord>.empty();
  final appsDone = appsSupported && appliedForServer.isNotEmpty;

  final requiredTotal = appsSupported ? 2 : 1;
  final requiredDone = (sourceDone ? 1 : 0) + (appsDone ? 1 : 0);

  return GetStartedPlan(
    sourceDone: sourceDone,
    modelCount: modelCount,
    appsDone: appsDone,
    appsStepShown: appsSupported,
    aliasDone: hasAliasGroup,
    requiredDone: requiredDone,
    requiredTotal: requiredTotal,
    visible: !hidden && requiredDone < requiredTotal,
  );
}

/// Onboarding checklist for the Dashboard tab.
///
/// Three steps: add a model source, configure the LLM apps installed on this
/// machine, and (optionally) set up an alias. Each renders its action button
/// until the step is done, jumping to the view that does the work. The X
/// dismisses the card permanently.
class GetStartedGuide extends ConsumerWidget {
  const GetStartedGuide({super.key});

  /// Tab indices of the shell branches the buttons jump to, matching
  /// `DashboardTab.values` order in `dashboard_screen.dart`.
  static const int _providersBranch = 1;
  static const int _aliasesBranch = 2;

  /// Prefer switching shell branches in place (keeps each tab's state); fall
  /// back to a plain route change when mounted without the shell (tests,
  /// home-screen previews).
  static void _goTo(
    BuildContext context, {
    required int branch,
    required String path,
  }) {
    final shell = StatefulNavigationShell.maybeOf(context);
    if (shell != null) {
      shell.goBranch(branch);
    } else {
      context.go(path);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connection = ref.watch(connectionNotifierProvider);
    final serverIdentity = connection.isConnected
        ? connection.config.serverIdentity
        : null;
    // A disconnected state has no server to have been dismissed on, so the
    // guide stays available rather than inheriting the last server's answer.
    final hidden =
        serverIdentity != null &&
        ref.watch(getStartedHiddenServersProvider).contains(serverIdentity);
    final downstreamsAsync = ref.watch(downstreamsProvider);
    final aliasesAsync = ref.watch(aliasesProvider);
    final appsSupported = ref.watch(clientProfilesSupportedProvider);
    final snapshotAsync = ref.watch(clientProfilesStateProvider);

    final plan = planGetStarted(
      downstreams: downstreamsAsync.valueOrNull,
      appsApplied: snapshotAsync.valueOrNull?.applied,
      serverIdentity: serverIdentity,
      appsSupported: appsSupported,
      hasAliasGroup: aliasesAsync.valueOrNull?.isNotEmpty ?? false,
      hidden: hidden,
    );
    if (!plan.visible) return const SizedBox.shrink();

    final l10n = context.l10n;
    final theme = Theme.of(context);

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.getStartedTitle,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                l10n.getStartedProgress(plan.requiredDone, plan.requiredTotal),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: l10n.getStartedHide,
                iconSize: 18,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close),
                onPressed: serverIdentity == null
                    ? null
                    : () => ref
                          .read(getStartedHiddenServersProvider.notifier)
                          .dismiss(serverIdentity),
              ),
            ],
          ),
          _GuideStep(
            number: 1,
            done: plan.sourceDone,
            title: l10n.getStartedStepSourceTitle,
            body: plan.sourceDone
                ? l10n.getStartedStepSourceDone(plan.modelCount)
                : l10n.getStartedStepSourceBody,
            action: plan.sourceDone
                ? null
                : _StepAction(
                    label: l10n.getStartedAddProvider,
                    onPressed: () => _goTo(
                      context,
                      branch: _providersBranch,
                      path: '/downstreams',
                    ),
                  ),
          ),
          if (plan.appsStepShown)
            _GuideStep(
              number: 2,
              done: plan.appsDone,
              title: l10n.getStartedStepAppsTitle,
              body: l10n.getStartedStepAppsBody,
              action: plan.appsDone
                  ? null
                  : _StepAction(
                      label: l10n.getStartedStepAppsAction,
                      onPressed: () => context.go('/settings/client-profiles'),
                    ),
            ),
          _GuideStep(
            number: plan.appsStepShown ? 3 : 2,
            done: plan.aliasDone,
            optional: true,
            title: l10n.getStartedStepAliasTitle,
            body: l10n.getStartedStepAliasBody,
            action: plan.aliasDone
                ? null
                : _StepAction(
                    label: l10n.getStartedStepAliasAction,
                    onPressed: () => _goTo(
                      context,
                      branch: _aliasesBranch,
                      path: '/aliases',
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// One numbered row of the guide: tick (or number), title, body and an
/// optional action button.
class _GuideStep extends StatelessWidget {
  final int number;
  final bool done;
  final bool optional;
  final String title;
  final String body;
  final Widget? action;

  const _GuideStep({
    required this.number,
    required this.done,
    this.optional = false,
    required this.title,
    required this.body,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final tickColor = done
        ? theme.colorScheme.primary
        : theme.colorScheme.outline;

    return Semantics(
      container: true,
      label: done ? '${l10n.getStartedDoneLabel}: $title' : title,
      child: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 20,
              height: 20,
              margin: const EdgeInsets.only(top: 1),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? theme.colorScheme.primary : null,
                border: Border.all(color: tickColor, width: 1.5),
              ),
              child: done
                  ? Icon(
                      Icons.check,
                      size: 13,
                      color: theme.colorScheme.onPrimary,
                    )
                  : Text(
                      '$number',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: optional && !done
                          ? theme.colorScheme.onSurfaceVariant
                          : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    body,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (action != null) ...[const SizedBox(height: 6), action!],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepAction extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;

  const _StepAction({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return FilledButton.tonal(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        minimumSize: const Size(0, 34),
        textStyle: Theme.of(
          context,
        ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w500),
      ),
      child: Text(label),
    );
  }
}
