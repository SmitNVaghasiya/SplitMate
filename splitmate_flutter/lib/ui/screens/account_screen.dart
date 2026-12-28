// Port of ui/screens/AccountScreen.kt. Grouped settings cards: a bordered card
// per section with plain Material ListTiles separated by dividers.

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../data/sync/sync_service.dart' show SyncPhase, SyncStatus;
import '../../providers/auth_providers.dart';
import '../../providers/providers.dart';
import '../../providers/settings_providers.dart';
import '../router.dart';
import '../theme/tokens.dart';
import 'account_currency_screen.dart' show currencyNames;
import 'account_theme_screen.dart' show themeModeLabels;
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

  Future<bool> _confirm(String title, String body, String action, {bool danger = false}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => _InfoDialog(
        title: title,
        body: [_DialogText(body)],
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            style: TextButton.styleFrom(foregroundColor: dialogContext.tokens.text2),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: danger
                ? FilledButton.styleFrom(
                    backgroundColor: dialogContext.tokens.dangerSolid, foregroundColor: SplitTokens.onDangerSolid)
                : null,
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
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
        body: [
          const _DialogText(
            'SplitMate works fully offline. All expense entries, group memberships, and settlement notes are stored on this phone.',
          ),
          if (ref.read(supabaseReadyProvider)) ...const [
            SizedBox(height: 16),
            _DialogText(
              'If you sign in, they are also copied to the SplitMate server, so your other phones and the members of your groups can see them.',
            ),
          ],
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
          if (ref.watch(supabaseReadyProvider)) ...[
            _SyncSection(onConfirm: _confirm),
            const SizedBox(height: 28),
          ],
          _SettingsGroup(
            label: 'Preferences',
            children: [
              _SettingTile(
                icon: Icons.currency_rupee,
                title: 'Currency',
                subtitle: '${currencyNames[ref.watch(currencySymbolProvider)]} (${ref.watch(currencySymbolProvider)})',
                onTap: () => context.push(Routes.accountCurrency),
              ),
              _SettingTile(
                icon: Icons.dark_mode_outlined,
                title: 'Theme',
                subtitle: themeModeLabels[ref.watch(themeModeProvider)]!,
                onTap: () => context.push(Routes.accountTheme),
              ),
            ],
          ),
          const SizedBox(height: 28),
          _SettingsGroup(
            label: kDebugMode ? 'Data & testing' : 'Data',
            children: [
              _SettingTile(
                icon: Icons.ios_share,
                title: 'Export',
                subtitle: 'Share expenses as CSV or PDF',
                onTap: () => context.push(Routes.export()),
              ),
              if (kDebugMode) _SettingTile( // wipes all data: never in release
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

/// Sign in / sync status. Only built when Supabase is configured (offline mode hides it).
class _SyncSection extends ConsumerWidget {
  const _SyncSection({required this.onConfirm});

  final Future<bool> Function(String title, String body, String action, {bool danger}) onConfirm;

  static String statusText(SyncStatus? s) {
    if (s == null) return 'Not synced yet';
    switch (s.phase) {
      case SyncPhase.syncing:
        return 'Syncing...';
      case SyncPhase.offline:
      case SyncPhase.error:
        return s.message ?? "Couldn't sync";
      case SyncPhase.idle:
        if (s.message != null) return s.message!;
        final at = s.lastSyncedAt;
        return at == null ? 'Tap to sync' : 'Up to date. Last synced ${DateFormat('d MMM, h:mm a').format(at)}';
    }
  }

  /// Pushes pending changes first; asks for a second confirmation when they could not be sent.
  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final actions = ref.read(authActionsProvider);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(canPop: false, child: Center(child: CircularProgressIndicator())),
    );
    final synced = await actions.pushPending();
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    final ok = synced
        ? await onConfirm('Sign out?', 'Everything is synced. Your data stays on this phone. Sign in again to keep syncing.', 'Sign out')
        : await onConfirm(
            "Some changes haven't synced",
            'They are saved on this phone and upload when you sign in with this same account again. '
            "If you sign in with a different account, this phone's data must be erased and those changes are lost.",
            'Sign out anyway',
            danger: true,
          );
    if (ok) await actions.signOut();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final email = ref.watch(signedInEmailProvider);
    final signedIn = ref.watch(signedInUidProvider) != null;
    if (!signedIn) {
      return _SettingsGroup(label: 'Sync', children: [
        _SettingTile(
          icon: Icons.login,
          title: 'Sign in',
          subtitle: 'Share groups and keep expenses in sync with friends',
          onTap: () => context.push(Routes.login),
        ),
      ]);
    }
    final service = ref.watch(syncServiceProvider);
    final status = ref.watch(syncStatusProvider).value;
    return _SettingsGroup(label: 'Sync', children: [
      _SettingTile(icon: Icons.account_circle_outlined, title: 'Signed in', subtitle: email ?? 'Your account'),
      _SettingTile(
        icon: Icons.sync,
        title: 'Sync now',
        subtitle: statusText(status),
        onTap: status?.phase == SyncPhase.syncing ? null : () => service?.syncNow(),
      ),
      if (status?.needsErase == true)
        _SettingTile(
          icon: Icons.delete_sweep_outlined,
          title: "Erase this phone's data",
          subtitle: 'Then download the data of this account',
          onTap: () async {
            if (await onConfirm(
              "Erase this phone's data?",
              'Everything on this phone is permanently deleted, including any changes that have not synced yet. '
              'It is then replaced by the data of the signed-in account. This cannot be undone.',
              'Erase',
              danger: true,
            )) {
              service?.eraseLocalAndSync();
            }
          },
        ),
      _SettingTile(
        icon: Icons.cloud_sync_outlined,
        title: 'Full resync',
        subtitle: 'Send and download everything again',
        onTap: () => service?.fullResync(),
      ),
      _SettingTile(
        icon: Icons.logout,
        title: 'Sign out',
        subtitle: 'Data stays on this phone',
        onTap: () => _signOut(context, ref),
      ),
    ]);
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
                  'Primary account · $currencySymbol',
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
