import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
    final groupsAsync = ref.watch(aliasesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Text('Aliases'),
            const SizedBox(width: 8),
            const HelpIcon(
              message:
                  "Change the actual model in use for client apps. e.g., "
                  "In order to let Claude Code (the client app) use "
                  "Deepseek V4 Flash (the downstream provider's model), "
                  "create a new alias group named 'claude.*', enable "
                  "regex pattern such that it matches 'claude-opus', "
                  "'claude-sonnet', and 'claude-haiku', then add "
                  "'deepseek-v4-flash' in output model IDs.",
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: () => ref.read(aliasesProvider.notifier).refresh(),
          ),
        ],
      ),
      body: groupsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => EmptyState(
          title: 'Error loading aliases',
          message: '$e',
          icon: Icons.error_outline,
        ),
        data: (groups) {
          if (groups.isEmpty) {
            return const EmptyState(
              title: 'No aliases yet',
              message:
                  'Create your first alias group to map input models to downstream providers.',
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
        tooltip: 'Add alias group',
        child: const Icon(Icons.add),
      ),
    );
  }
}
