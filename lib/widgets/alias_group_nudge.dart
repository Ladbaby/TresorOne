import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../models/alias.dart';
import '../models/downstream.dart';
import '../providers/alias_provider.dart';
import '../providers/downstream_provider.dart';
import 'confirm_dialog.dart';
import 'error_snackbar.dart';

/// What the disambiguation prompt should say, or `null` for "say nothing".
@visibleForTesting
class AliasGroupNudgePlan {
  /// `true` when an alias group already exists but is missing one or more
  /// providers that claim the model; `false` when no group exists yet.
  final bool isExtend;

  /// The providers to name in the prompt: the other claimants when creating a
  /// group, the missing claimants when extending one. Either way they are
  /// providers whose copy of the model would otherwise never be used.
  final List<Downstream> named;

  const AliasGroupNudgePlan({required this.isExtend, required this.named});
}

/// Providers that list [modelId], disabled ones included.
///
/// A disabled provider does not route, but it still claims the model, so
/// omitting it would make the alias group silently incomplete the moment it is
/// re-enabled. The prompt labels it `(disabled)` instead.
@visibleForTesting
List<Downstream> modelClaimants(List<Downstream> downstreams, String modelId) =>
    downstreams.where((d) => d.outputModelIds.contains(modelId)).toList();

/// Decides whether adding [modelId] to [downstreamId] left routing ambiguous,
/// and if so which of the two prompts applies.
///
/// Mirrors `ensureSharedModelAliasGroup` in the Tresor daemon's web UI: a
/// non-regex alias group named after a model is resolved *before* any
/// provider's own model claims, so the group's active option — visible and
/// switchable in the Aliases tab — decides who answers instead of provider
/// creation order.
///
/// Returns `null` when nothing should be offered:
///  * no *other* provider claims the model, so routing is already unambiguous;
///  * the group is a regex group, whose options and announced names are
///    deliberate user structure (the daemon leaves those untouched too);
///  * the group already lists every claimant.
@visibleForTesting
AliasGroupNudgePlan? planModelAliasGroupNudge({
  required List<Downstream> downstreams,
  required List<AliasGroup> groups,
  required String downstreamId,
  required String modelId,
}) {
  final claimants = modelClaimants(downstreams, modelId);
  if (!claimants.any((d) => d.id != downstreamId)) return null;

  final matches = groups.where((g) => g.inputModelId == modelId);
  final group = matches.isEmpty ? null : matches.first;
  if (group == null) {
    return AliasGroupNudgePlan(
      isExtend: false,
      named: claimants.where((d) => d.id != downstreamId).toList(),
    );
  }

  // There is no group-level regex flag on the wire; every option of a regex
  // group carries it. Same derivation as the Aliases tab.
  if (group.options.any((o) => o.isRegex)) return null;

  final listed = group.options.map((o) => o.downstreamId).toSet();
  final missing = claimants.where((d) => !listed.contains(d.id)).toList();
  if (missing.isEmpty) return null;
  return AliasGroupNudgePlan(isExtend: true, named: missing);
}

/// Offers to make routing explicit after [modelId] was added to
/// [downstreamId], when another provider also lists that model.
///
/// Call this only after the model add has already succeeded: everything here
/// is a follow-up convenience and it deliberately never throws. A failure is
/// a snackbar, and the pre-prompt checks fail closed — when the providers or
/// alias groups cannot be read, no prompt is shown rather than a wrong one.
Future<void> maybeOfferModelAliasGroup({
  required BuildContext context,
  required WidgetRef ref,
  required String downstreamId,
  required String modelId,
}) async {
  // Resolved before any await: a promoted ScaffoldState cannot be read across
  // an async gap. The messenger itself stays valid for the dialog's lifetime.
  final messenger = ScaffoldMessenger.maybeOf(context);

  // Cheap gate first: skip the alias round-trip entirely when no other
  // provider claims the model, which is the overwhelmingly common case.
  final cached = ref.read(downstreamsProvider).valueOrNull;
  if (cached == null) return;
  if (!modelClaimants(cached, modelId).any((d) => d.id != downstreamId)) {
    return;
  }

  // Re-read the groups rather than trusting the cache: the Aliases tab may
  // never have been opened, and a group created moments ago elsewhere must be
  // seen, or we would prompt over deliberate user structure.
  final groups = await ref.read(aliasesProvider.notifier).refreshSilently();
  if (groups == null || !context.mounted) return;

  final current = ref.read(downstreamsProvider).valueOrNull;
  if (current == null) return;
  final plan = planModelAliasGroupNudge(
    downstreams: current,
    groups: groups,
    downstreamId: downstreamId,
    modelId: modelId,
  );
  if (plan == null) return;

  final labels = plan.named.map(_labelOf).join(', ');
  final message = plan.isExtend
      ? 'Duplicated model name detected: $labels also provides "$modelId", but the alias group "$modelId" '
            'does not include it yet'
            '\n\nAdd it as a new option to the alias group?'
      : 'Duplicated model name detected: "$modelId" is also provided by $labels.\n\n'
            'Create an alias group "$modelId" in Aliases tab?\n';
  final confirmed = await showConfirmDialog(
    context: context,
    title: plan.isExtend ? 'Add to alias group?' : 'Create alias group?',
    message: message,
    confirmText: plan.isExtend ? 'Add' : 'Create',
    cancelText: 'Cancel',
    // Constructive, not destructive: keep the confirm button in the accent
    // color rather than red.
    destructive: false,
  );
  if (!confirmed) return;

  final bool created;
  final bool extended;
  try {
    final result = await ref
        .read(downstreamsProvider.notifier)
        .ensureModelAliasGroup(downstreamId, modelId);
    // Only these two statuses changed anything. Every other status means the
    // group already covered the model, or there was nothing to disambiguate.
    created = result.didCreate;
    extended = result.didExtend;
  } catch (e) {
    messenger?.showSnackBar(
      ErrorSnackbar(
        message: 'Alias group not updated: $e',
        backgroundColor: context.mounted
            ? Theme.of(context).colorScheme.error
            : null,
      ),
    );
    return;
  }

  final toast = created
      ? 'Created alias group $modelId'
      : extended
      ? 'Added to alias group $modelId'
      : null;
  if (toast == null) return;
  messenger?.showSnackBar(
    SnackBar(
      content: Text(toast),
      backgroundColor: context.mounted ? context.accent : null,
    ),
  );
}

String _labelOf(Downstream d) =>
    '"${d.name}"${d.isEnabled ? '' : ' (disabled)'}';
