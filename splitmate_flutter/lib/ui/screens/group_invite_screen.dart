// Shows a QR code + link that lets a friend copy this group onto their phone.
// Signed in: the QR carries the server invite code and friends join the real group.
// Offline: a local snapshot (name, type, icon, members); expenses are not included.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../domain/group_invite.dart';
import '../../providers/auth_providers.dart';
import '../../providers/getting_started_provider.dart';
import '../../providers/providers.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';

const inviteCopyNote = "Creates a copy of this group on your phone. Expenses don't sync yet.";
const inviteSyncNote =
    'Friends who scan this join this group and see its expenses. They need to sign in first.';

class GroupInviteScreen extends ConsumerWidget {
  const GroupInviteScreen({super.key, required this.groupId});

  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    final detailAsync = ref.watch(groupDetailProvider(groupId));
    final synced = ref.watch(syncServiceProvider) != null;

    return Scaffold(
      backgroundColor: tokens.bg,
      body: SafeArea(
        child: Column(
          children: [
            SplitMateTopBar(title: 'Invite to group', onBack: () => context.pop()),
            Expanded(
              child: detailAsync.when(
                loading: () => const LoadingView(),
                error: (_, _) => ErrorView(
                  message: "Couldn't load this group.",
                  onRetry: () => ref.invalidate(groupDetailProvider(groupId)),
                ),
                data: (d) {
                  if (d == null) return const EmptyView(title: 'Group not found');
                  final payload = synced
                      ? encodeServerInvite(d.groupInviteCode)
                      : encodeGroupInvite(GroupInvite(
                          name: d.groupName,
                          type: d.groupType,
                          icon: d.groupIconName,
                          members: [
                            for (final m in d.members)
                              if (!m.isCurrentUser) InviteMember(name: m.displayName, phone: m.phone),
                          ],
                        ));
                  if (payload == null) {
                    return const EmptyView(
                      icon: Icons.qr_code_2,
                      title: 'Group is too big for a QR code',
                      message: 'Remove some members and try again.',
                    );
                  }
                  final link = inviteLink(payload);
                  // The code is on screen: that is the last getting-started step.
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (context.mounted) ref.read(checklistFlagsProvider.notifier).markInvited();
                  });
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    children: [
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: SplitTokens.onAvatar, // QR needs a light tile in both themes
                            borderRadius: BorderRadius.circular(SplitRadius.card),
                          ),
                          child: Semantics(
                            label: 'QR code to join ${d.groupName}',
                            child: QrImageView(
                              data: link,
                              size: 240,
                              backgroundColor: SplitTokens.onAvatar,
                              eyeStyle: QrEyeStyle(
                                eyeShape: QrEyeShape.square,
                                color: SplitTokens.light.text,
                              ),
                              dataModuleStyle: QrDataModuleStyle(
                                dataModuleShape: QrDataModuleShape.square,
                                color: SplitTokens.light.text,
                              ),
                              errorStateBuilder: (_, _) =>
                                  const Center(child: Text("Couldn't draw the QR code.")),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        d.groupName,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleMedium!.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Ask your friend to open SplitMate and scan this code.',
                        textAlign: TextAlign.center,
                        style: text.bodySmall!.copyWith(color: tokens.text2),
                      ),
                      if (synced) ...[
                        const SizedBox(height: 4),
                        Center(
                          child: SelectableText(
                            'Code: ${d.groupInviteCode}',
                            style: text.bodySmall!.copyWith(color: tokens.text2, letterSpacing: 1),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 52,
                        child: FilledButton.icon(
                          onPressed: () => SharePlus.instance.share(ShareParams(
                            text: 'Join "${d.groupName}" on SplitMate: $link',
                            subject: 'Join ${d.groupName} on SplitMate',
                          )),
                          icon: const Icon(Icons.ios_share),
                          label: const Text('Share invite link'),
                          style: FilledButton.styleFrom(
                            backgroundColor: tokens.brand,
                            foregroundColor: tokens.onBrand,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: tokens.brandSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline, size: 20, color: tokens.brand),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(synced ? inviteSyncNote : inviteCopyNote,
                                  style: text.bodySmall!.copyWith(color: tokens.text)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
