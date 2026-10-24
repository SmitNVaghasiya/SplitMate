// Port of ui/screens/AccountScreen.kt. Proof screen for the forui look:
// neutral tiles, sage only on the primary action.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';

import '../../providers/providers.dart';
import '../router.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';

class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  Future<void> _confirmReset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => _InfoDialog(
        title: 'Reset sample data?',
        body: const [
          _DialogText(
            'This will restore the realistic initial groups (Goa Trip, Bro, Core Group) and friends for testing.',
          ),
        ],
        actions: [
          FButton(
            variant: FButtonVariant.ghost,
            onPress: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FButton(
            onPress: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Reset now'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    await runAction(
      context,
      () => ref.read(repositoryProvider).resetToSampleData(),
      success: 'Reset to initial sample data',
      failure: 'Failed to reset data',
      popOnSuccess: false,
    );
    if (mounted) context.go(Routes.groups);
  }

  void _showFaqDialog() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => _InfoDialog(
        title: 'SplitMate FAQ',
        body: const [
          _DialogHeading('How does SplitMate work?'),
          _DialogText(
            'SplitMate records shared expenses, computes pairwise net debts between people, and provides simple settle up tracking.',
          ),
          SizedBox(height: 16),
          _DialogHeading('What is debt simplification?'),
          _DialogText(
            'Debt simplification uses a minimum cash-flow algorithm to reduce the total number of payments needed in a group to settle all balances.',
          ),
        ],
        actions: [
          FButton(
            variant: FButtonVariant.outline,
            onPress: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showPrivacyDialog() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => _InfoDialog(
        title: 'Privacy & data',
        body: const [
          _DialogText(
            'SplitMate operates 100% offline-first using Room local SQLite storage. All expense entries, group memberships, and settlement notes are stored safely on your device.',
          ),
        ],
        actions: [
          FButton(
            variant: FButtonVariant.outline,
            onPress: () => Navigator.of(dialogContext).pop(),
            child: const Text('Understood'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;

    return Scaffold(
      appBar: const PreferredSize(
        preferredSize: Size.fromHeight(kToolbarHeight),
        child: SplitMateTopBar(title: 'Account'),
      ),
      backgroundColor: t.canvas,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const _ProfileHeader(),
          const SizedBox(height: 28),
          FTileGroup(
            label: const Text('Preferences'),
            children: [
              _settingTile(
                icon: FLucideIcons.indianRupee,
                title: 'Currency',
                subtitle: 'Indian Rupee (₹)',
                onPress: () {},
              ),
              _settingTile(
                icon: FLucideIcons.moon,
                title: 'Theme',
                subtitle: 'Follows system (light & dark)',
                onPress: () {},
              ),
            ],
          ),
          const SizedBox(height: 28),
          FTileGroup(
            label: const Text('Data & testing'),
            children: [
              _settingTile(
                icon: FLucideIcons.rotateCcw,
                title: 'Reset to sample data',
                subtitle: 'Reloads realistic groups, friends, and expenses',
                onPress: _confirmReset,
              ),
            ],
          ),
          const SizedBox(height: 28),
          FTileGroup(
            label: const Text('About'),
            children: [
              _settingTile(
                icon: FLucideIcons.circleHelp,
                title: 'Help & FAQ',
                subtitle: 'How balances and debt simplification work',
                onPress: _showFaqDialog,
              ),
              _settingTile(
                icon: FLucideIcons.lock,
                title: 'Privacy & offline mode',
                subtitle: 'Local Room SQLite security',
                onPress: _showPrivacyDialog,
              ),
              _settingTile(
                icon: FLucideIcons.info,
                title: 'SplitMate version',
                subtitle: 'v1.0.0 (Production Build)',
                onPress: () {},
                showChevron: false,
              ),
            ],
          ),
        ],
      ),
    );
  }

  FTile _settingTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onPress,
    bool showChevron = true,
  }) {
    final t = context.tokens;
    return FTile(
      prefix: Icon(icon, size: 20, color: t.textSecondary),
      title: Text(title),
      subtitle: Text(subtitle),
      suffix: showChevron ? Icon(FLucideIcons.chevronRight, size: 18, color: t.textMuted) : null,
      onPress: onPress,
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.border),
      ),
      child: Row(
        children: [
          FAvatar.raw(
            size: 56,
            style: FAvatarStyleDelta.delta(backgroundColor: t.brandLight),
            child: Text(
              'Y',
              style: TextStyle(color: t.brand, fontSize: 22, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'You',
                  style: text.titleMedium!.copyWith(color: t.textPrimary, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  'Primary account · INR (₹)',
                  style: text.bodySmall!.copyWith(color: t.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Calm, token-themed dialog shell with forui action buttons.
class _InfoDialog extends StatelessWidget {
  const _InfoDialog({required this.title, required this.body, required this.actions});

  final String title;
  final List<Widget> body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;

    return AlertDialog(
      backgroundColor: t.surface,
      surfaceTintColor: t.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: t.border),
      ),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
      title: Text(
        title,
        style: text.titleLarge!.copyWith(color: t.textPrimary, fontWeight: FontWeight.w600),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: body,
      ),
      actions: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            for (final (i, action) in actions.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              IntrinsicWidth(child: action),
            ],
          ],
        ),
      ],
    );
  }
}

class _DialogHeading extends StatelessWidget {
  const _DialogHeading(this.data);

  final String data;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      data,
      style: Theme.of(context).textTheme.titleSmall!.copyWith(
        color: context.tokens.textPrimary,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _DialogText extends StatelessWidget {
  const _DialogText(this.data);

  final String data;

  @override
  Widget build(BuildContext context) => Text(
    data,
    style: Theme.of(context).textTheme.bodyMedium!.copyWith(
      color: context.tokens.textSecondary,
      height: 1.45,
    ),
  );
}
