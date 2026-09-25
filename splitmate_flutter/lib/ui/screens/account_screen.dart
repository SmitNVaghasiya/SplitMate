// Port of ui/screens/AccountScreen.kt.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/providers.dart';
import '../router.dart';
import '../theme/colors.dart';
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
      builder: (dialogContext) {
        final text = Theme.of(dialogContext).textTheme;
        return AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text('Reset Sample Data?', style: text.titleLarge!.copyWith(color: AppColors.textPrimary)),
          content: Text(
            'This will restore the realistic initial groups (Goa Trip, Bro, Core Group) and friends for testing.',
            style: text.bodyMedium!.copyWith(color: AppColors.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.brand, foregroundColor: AppColors.canvas),
              child: const Text('Reset Now', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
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
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(
          'SplitMate FAQ',
          style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '• How does SplitMate work?',
              style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.brand),
            ),
            Text(
              'SplitMate records shared expenses, computes pairwise net debts between people, and provides simple settle up tracking.',
              style: Theme.of(dialogContext).textTheme.bodySmall!.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 10),
            const Text(
              '• What is debt simplification?',
              style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.brand),
            ),
            Text(
              'Debt simplification uses a minimum cash-flow algorithm to reduce the total number of payments needed in a group to settle all balances.',
              style: Theme.of(dialogContext).textTheme.bodySmall!.copyWith(color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close', style: TextStyle(color: AppColors.brand)),
          ),
        ],
      ),
    );
  }

  void _showPrivacyDialog() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(
          'Privacy & Data',
          style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold),
        ),
        content: Text(
          'SplitMate operates 100% offline-first using Room local SQLite storage. All expense entries, group memberships, and settlement notes are stored safely on your device.',
          style: Theme.of(dialogContext).textTheme.bodyMedium!.copyWith(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Understood', style: TextStyle(color: AppColors.brand)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: const SplitMateTopBar(title: 'Account'),
      ),
      backgroundColor: AppColors.canvas,
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _SectionCard(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  const UserAvatar(name: 'You', size: 52),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('You', style: text.titleMedium!.copyWith(fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                        const SizedBox(height: 2),
                        Text(
                          'Primary Account • INR (₹)',
                          style: text.bodySmall!.copyWith(color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('Preferences', style: text.titleSmall!.copyWith(fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
          const SizedBox(height: 16),
          _SectionCard(
            child: Column(
              children: [
                _AccountSettingRow(icon: Icons.attach_money, title: 'Currency', subtitle: 'Indian Rupee (₹)', onTap: () {}),
                const Divider(height: 1, color: AppColors.border),
                _AccountSettingRow(icon: Icons.dark_mode, title: 'Theme', subtitle: 'Dark charcoal & mint', onTap: () {}),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('Data & Testing', style: text.titleSmall!.copyWith(fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
          const SizedBox(height: 16),
          _SectionCard(
            child: _AccountSettingRow(
              icon: Icons.refresh,
              title: 'Reset to Sample Data',
              subtitle: 'Reloads realistic groups, friends, and expenses',
              onTap: _confirmReset,
            ),
          ),
          const SizedBox(height: 16),
          Text('About', style: text.titleSmall!.copyWith(fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
          const SizedBox(height: 16),
          _SectionCard(
            child: Column(
              children: [
                _AccountSettingRow(
                  icon: Icons.help_outline,
                  title: 'Help & FAQ',
                  subtitle: 'How balances and debt simplification work',
                  onTap: _showFaqDialog,
                ),
                const Divider(height: 1, color: AppColors.border),
                _AccountSettingRow(
                  icon: Icons.lock,
                  title: 'Privacy & Offline Mode',
                  subtitle: 'Local Room SQLite security',
                  onTap: _showPrivacyDialog,
                ),
                const Divider(height: 1, color: AppColors.border),
                _AccountSettingRow(
                  icon: Icons.info,
                  title: 'SplitMate Version',
                  subtitle: 'v1.0.0 (Production Build)',
                  onTap: () {},
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(16), child: child),
    );
  }
}

class _AccountSettingRow extends StatelessWidget {
  const _AccountSettingRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(icon, color: AppColors.brand, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.titleSmall!.copyWith(color: AppColors.textPrimary)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: text.bodySmall!.copyWith(color: AppColors.textSecondary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
