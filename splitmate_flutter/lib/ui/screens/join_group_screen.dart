// Join a group from a QR code or invite link: scan or paste, preview, then join.
// v1 invite (offline): creates a local copy, no expenses. v2 invite (server code,
// needs sign-in): joins the real group through the join_group RPC and syncs.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../data/sync/remote_api.dart' show InvitePreview, RemoteException, RemoteFailure;
import '../../domain/group_invite.dart';
import '../../domain/models.dart' show normalizePhone;
import '../../providers/auth_providers.dart';
import '../../providers/providers.dart';
import '../router.dart';
import '../theme/tokens.dart';
import 'group_invite_screen.dart' show inviteCopyNote;
import '../widgets/shared_widgets.dart';

class JoinGroupScreen extends ConsumerStatefulWidget {
  const JoinGroupScreen({super.key, this.payload});

  // Set when opened from a deep link (splitmate://join?d=...).
  final String? payload;

  @override
  ConsumerState<JoinGroupScreen> createState() => _JoinGroupScreenState();
}

class _JoinGroupScreenState extends ConsumerState<JoinGroupScreen> {
  final _pasteController = TextEditingController();
  GroupInvite? _invite;
  String? _serverCode;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.payload != null) {
      _serverCode = decodeServerInvite(widget.payload);
      if (_serverCode == null) {
        _invite = decodeGroupInvite(widget.payload);
        if (_invite == null) _error = "That invite link isn't valid.";
      }
    }
  }

  @override
  void dispose() {
    _pasteController.dispose();
    super.dispose();
  }

  void _accept(String raw, {required String badMessage}) {
    final code = decodeServerInvite(extractInvitePayload(raw));
    if (code != null) {
      setState(() {
        _serverCode = code;
        _error = null;
      });
      return;
    }
    final invite = decodeGroupInvite(extractInvitePayload(raw));
    setState(() {
      _invite = invite;
      _error = invite == null ? badMessage : null;
    });
  }

  Future<void> _create(GroupInvite invite) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final repo = ref.read(repositoryProvider);
      final people = await repo.allPeopleStream.first;
      final me = people.where((p) => p.isCurrentUser).firstOrNull;
      final myPhone = me?.phone == null ? null : normalizePhone(me!.phone!);
      final ids = <String>{if (me != null) me.id};

      for (final m in invite.members) {
        final phone = m.phone == null ? '' : normalizePhone(m.phone!);
        final nameKey = m.name.trim().toLowerCase();
        // The current user is never duplicated.
        if (nameKey == 'you' || (me != null && nameKey == me.displayName.trim().toLowerCase())) continue;
        if (phone.isNotEmpty && phone == myPhone) continue;
        if (phone.isNotEmpty) {
          ids.add(await repo.addOrGetPersonByPhone(name: m.name, phone: phone));
          continue;
        }
        final existing = people
            .where((p) => !p.isCurrentUser && p.displayName.trim().toLowerCase() == nameKey)
            .firstOrNull;
        ids.add(existing?.id ?? await repo.addPerson(m.name));
      }

      final groupId = await repo.createGroup(
        name: invite.name,
        type: invite.type,
        iconName: invite.icon,
        memberIds: ids.toList(),
      );
      if (!mounted) return;
      context.go(Routes.groupDetail(groupId));
      messenger.showSnackBar(SnackBar(content: Text('Group "${invite.name}" created')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't create the group. Try again.")));
      if (mounted) setState(() => _busy = false);
    }
  }

  void _back() => context.canPop() ? context.pop() : context.go(Routes.groups);

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final invite = _invite;
    return Scaffold(
      backgroundColor: tokens.bg,
      body: SafeArea(
        child: Column(
          children: [
            SplitMateTopBar(
                title: invite == null && _serverCode == null ? 'Join a group' : 'Join group', onBack: _back),
            Expanded(
              child: _serverCode != null
                  ? _ServerJoinView(code: _serverCode!, onCancel: () => setState(() => _serverCode = null))
                  : invite == null
                  ? _ScanView(
                      pasteController: _pasteController,
                      error: _error,
                      onCode: (raw) => _accept(raw, badMessage: "That isn't a SplitMate group code."),
                      onPaste: () =>
                          _accept(_pasteController.text, badMessage: "That isn't a valid invite link."),
                    )
                  : _PreviewView(
                      invite: invite,
                      busy: _busy,
                      onCreate: () => _create(invite),
                      onCancel: () => setState(() {
                        _invite = null;
                        _error = null;
                      }),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServerJoinView extends ConsumerStatefulWidget {
  const _ServerJoinView({required this.code, required this.onCancel});

  final String code;
  final VoidCallback onCancel;

  @override
  ConsumerState<_ServerJoinView> createState() => _ServerJoinViewState();
}

class _ServerJoinViewState extends ConsumerState<_ServerJoinView> {
  Future<({InvitePreview preview, bool canClaim})>? _load;
  String? _claimId; // null = join as a new person
  bool _busy = false;
  bool _asked = false; // I was removed before, so the members decide
  String? _error;

  static String _message(Object e, {required String fallback}) {
    if (e is RemoteException) {
      if (e.kind == RemoteFailure.network) return 'No internet connection. Check it and try again.';
      final d = e.detail.toLowerCase();
      if (d.contains('invalid invite')) return "That invite isn't valid any more.";
      if (d.contains('already claimed')) return 'Someone already took that name. Pick another one.';
    }
    return fallback;
  }

  Future<({InvitePreview preview, bool canClaim})> _fetch() async {
    final service = ref.read(syncServiceProvider)!;
    final preview = await service.previewInvite(widget.code);
    return (preview: preview, canClaim: await service.canClaimContact());
  }

  Future<void> _join() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final groupId = await ref.read(syncServiceProvider)!.joinGroup(widget.code, claimPersonId: _claimId);
      if (!mounted) return;
      if (groupId == null) {
        setState(() => _asked = true);
        return;
      }
      context.go(Routes.groupDetail(groupId));
      messenger.showSnackBar(const SnackBar(content: Text('You joined the group')));
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _message(e, fallback: "Couldn't join the group. Try again.");
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    if (!ref.watch(supabaseReadyProvider)) {
      return const EmptyView(
        icon: Icons.cloud_off_outlined,
        title: 'Sync is not set up',
        message: "This invite needs sync, which isn't available on this phone.",
      );
    }
    final service = ref.watch(syncServiceProvider);
    if (service == null) {
      return EmptyView(
        icon: Icons.login,
        title: 'Sign in to join',
        message: 'Sign in with your email, then open this invite again.',
        action: FilledButton(
          onPressed: () => context.push(Routes.login),
          style: FilledButton.styleFrom(backgroundColor: tokens.brand, foregroundColor: tokens.onBrand),
          child: const Text('Sign in'),
        ),
      );
    }
    _load ??= _fetch();
    return FutureBuilder(
      future: _load,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const LoadingView();
        if (snap.hasError) {
          return ErrorView(
            message: _message(snap.error!, fallback: "Couldn't open this invite."),
            onRetry: () => setState(() => _load = _fetch()),
          );
        }
        final (:preview, :canClaim) = snap.data!;
        if (_asked) {
          return EmptyView(
            icon: Icons.hourglass_empty,
            title: 'We asked the group',
            message: "You were in ${preview.name} before, so a member has to let you back in. "
                "It shows up here once they do.",
            action: FilledButton(onPressed: () => context.go(Routes.groups), child: const Text('OK')),
          );
        }
        final choices = canClaim ? preview.unclaimed : const <({String id, String name})>[];
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Text(preview.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.headlineSmall!.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            if (choices.isNotEmpty) ...[
              Text('Which one are you?', style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: tokens.surface,
                  borderRadius: BorderRadius.circular(SplitRadius.card),
                  border: Border.all(color: tokens.border),
                ),
                child: Column(
                  children: [
                    for (final c in choices) _choice(context, c.id, c.name),
                    _choice(context, null, "None of these, I'm new"),
                  ],
                ),
              ),
            ] else
              Text('You will be added to this group as a new member.',
                  style: text.bodyMedium!.copyWith(color: tokens.text2)),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: text.bodyMedium!.copyWith(color: tokens.danger)),
            ],
            const SizedBox(height: 16),
            SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: _busy ? null : _join,
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.brand,
                  foregroundColor: tokens.onBrand,
                  disabledBackgroundColor: tokens.border,
                  disabledForegroundColor: tokens.text3,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text(_busy ? 'Joining...' : 'Join group'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 48,
              child: TextButton(onPressed: _busy ? null : widget.onCancel, child: const Text('Scan a different code')),
            ),
          ],
        );
      },
    );
  }

  Widget _choice(BuildContext context, String? id, String name) {
    final tokens = context.tokens;
    final selected = _claimId == id;
    return InkWell(
      onTap: _busy ? null : () => setState(() => _claimId = id),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            const SizedBox(width: 8),
            Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off,
                color: selected ? tokens.brand : tokens.text3),
            const SizedBox(width: 12),
            Expanded(
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: tokens.text)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScanView extends StatelessWidget {
  const _ScanView({
    required this.pasteController,
    required this.error,
    required this.onCode,
    required this.onPaste,
  });

  final TextEditingController pasteController;
  final String? error;
  final ValueChanged<String> onCode;
  final VoidCallback onPaste;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.of(context).viewInsets.bottom),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(SplitRadius.card),
          child: SizedBox(
            height: 280,
            child: MobileScanner(
              onDetect: (capture) {
                final raw = capture.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
                if (raw != null) onCode(raw);
              },
              errorBuilder: (context, err) =>
                  _CameraProblem(denied: err.errorCode == MobileScannerErrorCode.permissionDenied),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text('Point the camera at a SplitMate group QR code.',
            textAlign: TextAlign.center, style: text.bodySmall!.copyWith(color: tokens.text2)),
        if (error != null) ...[
          const SizedBox(height: 12),
          Text(error!, style: text.bodyMedium!.copyWith(color: tokens.danger)),
        ],
        const SizedBox(height: 24),
        Text('Or paste an invite link', style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        TextField(
          controller: pasteController,
          keyboardType: TextInputType.url,
          autocorrect: false,
          style: TextStyle(color: tokens.text),
          decoration: const InputDecoration(hintText: 'splitmate://join?d=...'),
          onSubmitted: (_) => onPaste(),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 52,
          child: OutlinedButton(
            onPressed: onPaste,
            style: OutlinedButton.styleFrom(
              foregroundColor: tokens.brand,
              side: BorderSide(color: tokens.brand),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: const Text('Use link'),
          ),
        ),
      ],
    );
  }
}

class _CameraProblem extends StatelessWidget {
  const _CameraProblem({required this.denied});

  final bool denied;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    return ColoredBox(
      color: tokens.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.no_photography_outlined, size: 36, color: tokens.text3),
            const SizedBox(height: 8),
            Text(
              denied ? 'Camera access is off' : "Couldn't start the camera",
              style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              denied
                  ? 'Allow camera access in Settings to scan, or paste the invite link below.'
                  : 'You can paste the invite link below instead.',
              textAlign: TextAlign.center,
              style: text.bodySmall!.copyWith(color: tokens.text2),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewView extends StatelessWidget {
  const _PreviewView({
    required this.invite,
    required this.busy,
    required this.onCreate,
    required this.onCancel,
  });

  final GroupInvite invite;
  final bool busy;
  final VoidCallback onCreate;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text(invite.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: text.headlineSmall!.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(invite.type, style: text.bodyMedium!.copyWith(color: tokens.text2)),
        const SizedBox(height: 16),
        Text('Members', style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(SplitRadius.card),
            border: Border.all(color: tokens.border),
          ),
          child: Column(
            children: [
              _row(context, Icons.person, 'You'),
              for (final m in invite.members) _row(context, Icons.person_outline, m.name),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: tokens.brandSoft, borderRadius: BorderRadius.circular(12)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 20, color: tokens.brand),
              const SizedBox(width: 10),
              Expanded(child: Text(inviteCopyNote, style: text.bodySmall!.copyWith(color: tokens.text))),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 52,
          child: FilledButton(
            onPressed: busy ? null : onCreate,
            style: FilledButton.styleFrom(
              backgroundColor: tokens.brand,
              foregroundColor: tokens.onBrand,
              disabledBackgroundColor: tokens.border,
              disabledForegroundColor: tokens.text3,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: const Text('Create group'),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 48,
          child: TextButton(onPressed: busy ? null : onCancel, child: const Text('Scan a different code')),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, IconData icon, String name) {
    final tokens = context.tokens;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Icon(icon, color: tokens.brand),
          const SizedBox(width: 12),
          Expanded(
            child: Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: tokens.text)),
          ),
        ],
      ),
    );
  }
}
