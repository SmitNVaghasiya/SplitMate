// Port of ui/screens/AccountScreen.kt. Grouped settings cards: a bordered card
// per section with plain Material ListTiles separated by dividers.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            style: TextButton.styleFrom(foregroundColor: dialogContext.tokens.text2),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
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
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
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
            'SplitMate works fully offline. All expense entries, group memberships, and settlement notes are stored on this phone.',
          ),
        ],
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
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
      backgroundColor: t.bg,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const _ProfileHeader(),
          const SizedBox(height: 28),
          _SettingsGroup(
            label: 'Preferences',
            children: [
              _SettingTile(
                icon: Icons.currency_rupee,
                title: 'Currency',
                subtitle: 'Indian Rupee (₹)',
                onTap: () {},
              ),
              _SettingTile(
                icon: Icons.dark_mode_outlined,
                title: 'Theme',
                subtitle: 'Follows system (light & dark)',
                onTap: () {},
              ),
            ],
          ),
          const SizedBox(height: 28),
          _SettingsGroup(
            label: 'Data & testing',
            children: [
              _SettingTile(
                icon: Icons.restart_alt,
                title: 'Reset to sample data',
                subtitle: 'Reloads realistic groups, friends, and expenses',
                onTap: _confirmReset,
              ),
            ],
          ),
          const SizedBox(height: 28),
          _SettingsGroup(
            label: 'About',
            children: [
              _SettingTile(
                icon: Icons.help_outline,
                title: 'Help & FAQ',
                subtitle: 'How balances and debt simplification work',
                onTap: _showFaqDialog,
              ),
              _SettingTile(
                icon: Icons.lock_outline,
                title: 'Privacy & offline mode',
                subtitle: 'Data stays on this phone',
                onTap: _showPrivacyDialog,
              ),
              const _SettingTile(
                icon: Icons.info_outline,
                title: 'SplitMate version',
                subtitle: 'v1.0.0 (Production Build)',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Section label above a bordered card whose rows are split by dividers.
class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.label, required this.children});

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(label, style: text.labelLarge!.copyWith(color: t.text2)),
        ),
        // Material (not a decorated Container) so ListTile ink shows on the card.
        Material(
          color: t.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(SplitRadius.card),
            side: BorderSide(color: t.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final (i, child) in children.indexed) ...[
                if (i > 0) Divider(height: 1, thickness: 1, color: t.border),
                child,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingTile extends StatelessWidget {
  const _SettingTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;

    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Icon(icon, size: 20, color: t.icon),
      title: Text(title, style: text.titleSmall),
      subtitle: Text(subtitle, style: text.bodySmall!.copyWith(color: t.text2)),
      trailing: onTap == null ? null : Icon(Icons.chevron_right, size: 20, color: t.text3),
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
        borderRadius: BorderRadius.circular(SplitRadius.card),
        border: Border.all(color: t.border),
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: t.brandSoft, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Text(
              'Y',
              style: text.titleLarge!.copyWith(color: t.brand, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('You', style: text.titleMedium!.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(
                  'Primary account · INR (₹)',
                  style: text.bodySmall!.copyWith(color: t.text2),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Token-themed dialog shell with a right-aligned action row.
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
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SplitRadius.card),
        side: BorderSide(color: t.border),
      ),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
      title: Text(title, style: text.titleLarge!.copyWith(fontWeight: FontWeight.w600)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: body,
      ),
      actions: actions,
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
          style: Theme.of(context).textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w600),
        ),
      );
}

class _DialogText extends StatelessWidget {
  const _DialogText(this.data);

  final String data;

  @override
  Widget build(BuildContext context) => Text(
        data,
        style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: context.tokens.text2, height: 1.45),
      );
}
