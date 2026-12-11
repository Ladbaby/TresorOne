import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import '../../models/alias.dart';
import '../../providers/alias_provider.dart';
import '../../widgets/confirm_dialog.dart';

/// Group-level mutations shared by the card view's group section and the
/// routing-graph view.
///
/// Both renderings edit the same group in the same three ways (change the
/// route mode, reorder options, delete the group), so the calls, the in-flight
/// guard and the inline error text live here once instead of twice.
///
/// In-flight saves are tracked in [_saving] and surfaced to the caller, which
/// disables its controls while a write is outstanding.
mixin AliasGroupSave<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool _saving = false;
  String? _error;

  /// True while a group-level write is outstanding.
  bool get saving => _saving;

  /// The last failed write's message, or null. Rendered by the caller.
  String? get saveError => _error;

  /// Clears [saveError] before a new attempt, so a stale message cannot
  /// survive the operation that replaced it.
  void clearSaveError() => _error = null;

  /// Persist a route-mode change and/or an option reorder.
  Future<void> saveGroup(
    String inputModelId, {
    AliasRouteMode? mode,
    List<String>? order,
  }) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(aliasesProvider.notifier)
          .updateGroup(inputModelId, routeMode: mode, optionOrder: order);
    } catch (e) {
      if (mounted) {
        setState(() => _error = context.l10n.aliasSaveRoutingFailed('$e'));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Move the option at [index] by [offset] and persist the new order.
  Future<void> moveOption(
    String inputModelId,
    List<Alias> options,
    int index,
    int offset,
  ) {
    final order = options.map((a) => a.id).toList();
    final id = order.removeAt(index);
    order.insert(index + offset, id);
    return saveGroup(inputModelId, order: order);
  }

  /// Confirm, then delete the whole group.
  Future<void> confirmDeleteGroup(String inputModelId) async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context: context,
      title: l10n.aliasDeleteGroupTitle,
      message: l10n.aliasDeleteGroupMessage(inputModelId),
      confirmText: l10n.aliasDeleteGroupConfirm,
    );
    if (!confirmed) return;
    await ref.read(aliasesProvider.notifier).deleteGroup(inputModelId);
  }
}
