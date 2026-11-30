import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/l10n.dart';
import '../../providers/alias_provider.dart';
import '../../utils/haptic_feedback.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/help_icon.dart';
import 'alias_list_view.dart';

/// Aliases screen — list view only.
///
/// Each input model (e.g. `claude-opus.*`, `claude-sonnet`) is rendered as
/// an expandable group containing its downstream model options. Tapping a
/// group header toggles its options.
class AliasListScreen extends ConsumerStatefulWidget {
  const AliasListScreen({super.key});

  @override
  ConsumerState<AliasListScreen> createState() => _AliasListScreenState();
}

class _AliasListScreenState extends ConsumerState<AliasListScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(aliasesProvider.notifier).refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final groupsAsync = ref.watch(aliasesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Text(l10n.navAliases),
            const SizedBox(width: 8),
            HelpIcon(message: l10n.aliasListHelp),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: l10n.widgetRefresh,
            onPressed: () => ref.read(aliasesProvider.notifier).refresh(),
          ),
        ],
      ),
      body: groupsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => EmptyState(
          title: l10n.aliasErrorLoading,
          message: '$e',
          icon: Icons.error_outline,
        ),
        data: (groups) {
          if (groups.isEmpty) {
            return EmptyState(
              title: l10n.aliasEmptyTitle,
              message: l10n.aliasEmptyMessage,
              icon: Icons.label_outline,
            );
          }
          return AliasListView(groups: groups);
        },
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'alias_fab',
        onPressed: () {
          feedBack();
          context.push('/aliases/new');
        },
        tooltip: l10n.aliasAddGroupTooltip,
        child: const Icon(Icons.add),
      ),
    );
  }
}
