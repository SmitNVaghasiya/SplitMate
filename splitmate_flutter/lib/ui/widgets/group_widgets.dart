// Groups tab widgets: compact summary row, filter sheet, generated thumbnail,
// and the Splitwise-style GroupRow / NonGroupRow (Phase A — see
// Plans/26/09/2026/groups-redesign-and-add-expense-plan.md).
//
// Kept out of shared_widgets.dart on purpose (only groups_screen.dart uses
// these today); promote to shared_widgets.dart if a second screen needs them.

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../theme/tokens.dart';
import '../format.dart' show money;

// D16: the four Groups-tab filter options.
enum GroupFilter { all, outstanding, youOwe, owedToYou }

bool groupFilterMatches(GroupFilter filter, List<int> balances) {
  switch (filter) {
    case GroupFilter.all:
      return true;
    case GroupFilter.outstanding:
      return balances.isNotEmpty;
    case GroupFilter.youOwe:
      return balances.any((b) => b < 0);
    case GroupFilter.owedToYou:
      return balances.any((b) => b > 0);
  }
}

// ---------------------------------------------------------------------------
// Compact "you are owed / you owe" row, replaces BalanceSummaryCard on Groups.
// ---------------------------------------------------------------------------
class CompactGroupsSummaryRow extends StatelessWidget {
  const CompactGroupsSummaryRow({
    super.key,
    required this.owedToUser,
    required this.userOwes,
    required this.filterActive,
    required this.onFilterTap,
  });

  final int owedToUser;
  final int userOwes;
  final bool filterActive;
  final VoidCallback onFilterTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;
    final allSettled = owedToUser <= 0 && userOwes <= 0;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: allSettled
                ? Text(
                    'You are all settled up',
                    style: text.bodyMedium!.copyWith(color: tokens.text2),
                  )
                : Wrap(
                    spacing: 16,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _AmountChunk(label: 'You are owed', amount: owedToUser, color: tokens.pos),
                      _AmountChunk(label: 'You owe', amount: userOwes, color: tokens.neg),
                    ],
                  ),
          ),
          IconButton(
            onPressed: onFilterTap,
            tooltip: 'Filter groups',
            icon: Icon(Icons.tune, color: filterActive ? tokens.brand : tokens.text2),
          ),
        ],
      ),
    );
  }
}

class _AmountChunk extends StatelessWidget {
  const _AmountChunk({required this.label, required this.amount, required this.color});

  final String label;
  final int amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return RichText(
      text: TextSpan(
        style: text.bodyMedium!.copyWith(color: context.tokens.text2),
        children: [
          TextSpan(text: '$label '),
          TextSpan(
            text: money(amount),
            style: TextStyle(color: color, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Filter bottom sheet (D16).
// ---------------------------------------------------------------------------
Future<GroupFilter?> showGroupFilterSheet(BuildContext context, GroupFilter current) {
  final tokens = context.tokens;
  return showModalBottomSheet<GroupFilter>(
    context: context,
    backgroundColor: tokens.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (sheetContext) {
      Widget option(GroupFilter value, String label) => ListTile(
            leading: Icon(
              current == value ? Icons.radio_button_checked : Icons.radio_button_off,
              color: current == value ? tokens.brand : tokens.text2,
            ),
            title: Text(label, style: TextStyle(color: tokens.text)),
            onTap: () => Navigator.of(sheetContext).pop(value),
          );

      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Filter groups',
                  style: TextStyle(color: tokens.text, fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
            ),
            option(GroupFilter.all, 'All'),
            option(GroupFilter.outstanding, 'Outstanding balances'),
            option(GroupFilter.youOwe, 'Groups you owe'),
            option(GroupFilter.owedToYou, 'Groups that owe you'),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}

// ---------------------------------------------------------------------------
// Generated group thumbnail (D15 / A4). Same seed always produces the same
// thumbnail (stable per-group), non-group expenses use a fixed variant.
// ---------------------------------------------------------------------------
class GroupThumbnail extends StatelessWidget {
  const GroupThumbnail({super.key, required this.seed, required this.type, this.size = 88})
      : _nonGroup = false;

  const GroupThumbnail.nonGroup({super.key, this.size = 88})
      : seed = '__non_group__',
        type = 'NonGroup',
        _nonGroup = true;

  final String seed;
  final String type;
  final double size;
  final bool _nonGroup;

  // Exposed for tests: same seed -> same palette index every time.
  static int paletteIndexFor(String seed) {
    final rnd = math.Random(seed.hashCode);
    return rnd.nextInt(SplitTokens.avatarPalette.length);
  }

  // Fixed avatarPalette index used for the Non-group expenses thumbnail base.
  static const int _nonGroupPaletteIndex = 4;

  static IconData _iconForType(String type) {
    switch (type) {
      case 'Trip':
        return Icons.flight_takeoff;
      case 'Home':
        return Icons.home_outlined;
      case 'Couple':
        return Icons.favorite_border;
      case 'NonGroup':
        return Icons.person_outline;
      default:
        return Icons.receipt_long;
    }
  }

  static Color _lighten(Color color, double amount) {
    final hsl = HSLColor.fromColor(color);
    return hsl.withLightness((hsl.lightness + amount).clamp(0.0, 1.0)).toColor();
  }

  static Color _darken(Color color, double amount) {
    final hsl = HSLColor.fromColor(color);
    return hsl.withLightness((hsl.lightness - amount).clamp(0.0, 1.0)).toColor();
  }

  @override
  Widget build(BuildContext context) {
    final base = _nonGroup
        ? SplitTokens.avatarPalette[_nonGroupPaletteIndex]
        : SplitTokens.avatarPalette[paletteIndexFor(seed)];
    final accentA = _lighten(base, 0.16);
    final accentB = _darken(base, 0.16);

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _ThumbnailPainter(base: base, accentA: accentA, accentB: accentB),
          child: Center(
            child: Icon(_iconForType(type), color: SplitTokens.onAvatar, size: size * 0.4),
          ),
        ),
      ),
    );
  }
}

class _ThumbnailPainter extends CustomPainter {
  _ThumbnailPainter({required this.base, required this.accentA, required this.accentB});

  final Color base;
  final Color accentA;
  final Color accentB;

  @override
  void paint(Canvas bg, Size size) {
    bg.drawRect(Offset.zero & size, Paint()..color = base);

    final w = size.width;
    final h = size.height;

    final path1 = Path()
      ..moveTo(w * 0.32, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h * 0.58)
      ..close();
    bg.drawPath(path1, Paint()..color = accentA.withValues(alpha: 0.9));

    final path2 = Path()
      ..moveTo(0, h * 0.42)
      ..lineTo(w * 0.55, h)
      ..lineTo(0, h)
      ..close();
    bg.drawPath(path2, Paint()..color = accentB.withValues(alpha: 0.9));
  }

  @override
  bool shouldRepaint(covariant _ThumbnailPainter oldDelegate) =>
      oldDelegate.base != base || oldDelegate.accentA != accentA || oldDelegate.accentB != accentB;
}

// ---------------------------------------------------------------------------
// Row bodies (D3, D4).
// ---------------------------------------------------------------------------
class GroupRow extends StatelessWidget {
  const GroupRow({super.key, required this.group, required this.onTap, this.removed = false, this.left = false, this.requests = 0});

  final Group group;
  final bool removed; // I am not in it any more
  final bool left; // because I left
  final int requests; // waiting for an answer from its members
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _ThumbnailRow(
      thumbnail: GroupThumbnail(seed: group.id, type: group.type),
      title: group.name,
      netBalance: group.userNetBalance,
      userDebts: group.userDebts,
      note: removed
          ? (left ? 'You left this group' : 'You were removed from this group')
          : requests == 0
              ? null
              : requests == 1
                  ? '1 request waits for an answer'
                  : '$requests requests wait for an answer',
      onTap: onTap,
    );
  }
}

class NonGroupRow extends StatelessWidget {
  const NonGroupRow({super.key, required this.summary, required this.onTap});

  final NonGroupSummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _ThumbnailRow(
      thumbnail: const GroupThumbnail.nonGroup(),
      title: 'Non-group expenses',
      netBalance: summary.userNetBalance,
      userDebts: summary.userDebts,
      onTap: onTap,
    );
  }
}

class _ThumbnailRow extends StatelessWidget {
  const _ThumbnailRow({
    required this.thumbnail,
    required this.title,
    required this.netBalance,
    required this.userDebts,
    required this.onTap,
    this.note,
  });

  final String? note;
  final Widget thumbnail;
  final String title;
  final int netBalance;
  final List<PairwiseDebt> userDebts;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;
    final settled = openBalances(netBalance, userDebts).isEmpty;
    final statusColor = netBalance > 0
        ? tokens.pos
        : netBalance < 0
            ? tokens.neg
            : tokens.text3;
    final statusLabel = settled
        ? 'settled up'
        : netBalance == 0
            ? 'you owe as much as you are owed'
        : netBalance > 0
            ? 'you are owed ${money(netBalance)}'
            : 'you owe ${money(netBalance)}';

    final lines = settled ? const <PairwiseDebt>[] : userDebts;
    final shown = lines.take(3).toList();
    final extra = lines.length - shown.length;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            thumbnail,
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: text.titleMedium!.copyWith(color: tokens.text),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(statusLabel, style: text.bodyMedium!.copyWith(color: statusColor)),
                  if (note != null) Text(note!, style: text.bodySmall!.copyWith(color: tokens.text2)),
                  if (shown.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    for (final debt in shown) _DebtLine(debt: debt),
                  ],
                  if (extra > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text('+$extra more', style: text.bodySmall!.copyWith(color: tokens.text3)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DebtLine extends StatelessWidget {
  const _DebtLine({required this.debt});

  final PairwiseDebt debt;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;
    final userIsCreditor = debt.toPerson.isCurrentUser;
    final otherName = userIsCreditor ? debt.fromPerson.displayName : debt.toPerson.displayName;
    final amountStr = money(debt.amount);
    final color = userIsCreditor ? tokens.pos : tokens.neg;

    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: RichText(
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        text: TextSpan(
          style: text.bodySmall!.copyWith(color: tokens.text2),
          children: userIsCreditor
              ? [
                  TextSpan(text: '$otherName owes you '),
                  TextSpan(text: amountStr, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
                ]
              : [
                  TextSpan(text: 'You owe $otherName '),
                  TextSpan(text: amountStr, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
                ],
        ),
      ),
    );
  }
}
