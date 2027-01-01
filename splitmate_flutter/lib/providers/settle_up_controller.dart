// Settle up form: amount / method / note state, validation and save.
// Money is int paise.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/models.dart';
import '../ui/format.dart';
import 'group_request_providers.dart';
import 'providers.dart';

typedef SettleUpArgs = ({String friendId, String? groupId, int defaultAmount, bool friendOwesUser});

const _keep = Object();

class SettleUpState {
  const SettleUpState({
    required this.defaultAmount,
    this.amountText = '',
    this.paymentMethod = 'UPI',
    this.note = '',
    this.saving = false,
    this.error,
    this.friendsReady = true,
  });

  // False until the friends balances are loaded (friend-page settle up needs
  // them to split the payment); save stays disabled meanwhile.
  final bool friendsReady;
  final int defaultAmount; // paise, what the balance currently is (0 if unknown)
  final String amountText;
  final String paymentMethod;
  final String note;
  final bool saving;
  final String? error;

  int get amount => parsePaise(amountText) ?? 0;
  bool get isValid => amount > 0;
  bool get canSave => isValid && friendsReady;

  /// Shown (not blocking) when the payment is more than the balance.
  String? get overpayWarning => defaultAmount > 0 && amount > defaultAmount
      ? 'This is more than the ${money(defaultAmount)} balance. The extra becomes a new balance the other way.'
      : null;

  /// Paise of the balance that stays unpaid (or overpaid) after this payment.
  int get remaining => (defaultAmount - amount).abs();

  SettleUpState copyWith({
    String? amountText,
    String? paymentMethod,
    String? note,
    bool? saving,
    bool? friendsReady,
    Object? error = _keep,
  }) {
    return SettleUpState(
      friendsReady: friendsReady ?? this.friendsReady,
      defaultAmount: defaultAmount,
      amountText: amountText ?? this.amountText,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      note: note ?? this.note,
      saving: saving ?? this.saving,
      error: identical(error, _keep) ? this.error : error as String?,
    );
  }
}

final settleUpControllerProvider =
    NotifierProvider.autoDispose.family<SettleUpController, SettleUpState, SettleUpArgs>(
  SettleUpController.new,
);

class SettleUpController extends Notifier<SettleUpState> {
  SettleUpController(this.args);

  final SettleUpArgs args;

  @override
  SettleUpState build() {
    // Only the friend page (no group) reads friendsProvider on save.
    final needsFriends = args.groupId == null;
    if (needsFriends) {
      ref.listen(friendsProvider, (_, next) {
        if (next.hasValue && !state.friendsReady) state = state.copyWith(friendsReady: true);
      });
    }
    return SettleUpState(
      defaultAmount: args.defaultAmount,
      amountText: args.defaultAmount > 0 ? paiseToInputText(args.defaultAmount) : '',
      friendsReady: !needsFriends || ref.read(friendsProvider).hasValue,
    );
  }

  void setAmountText(String v) => state = state.copyWith(amountText: v, error: null);
  void setPaymentMethod(String v) => state = state.copyWith(paymentMethod: v);
  void setNote(String v) => state = state.copyWith(note: v);

  /// The payment [save] recorded; null when it was split over several groups
  /// (each part is then added from its own page).
  String? savedId;

  /// Records the payment. Returns true on success; otherwise
  /// [SettleUpState.error] holds the message to show.
  Future<bool> save() async {
    if (state.saving) return false;
    final user = ref.read(currentUserProvider);
    if (!state.isValid) {
      state = state.copyWith(error: 'Enter an amount');
      return false;
    }
    if (!state.friendsReady) {
      state = state.copyWith(error: 'Balances are still loading, try again');
      return false;
    }
    if (user == null) {
      state = state.copyWith(error: 'Failed to record payment');
      return false;
    }
    final s = state;
    state = s.copyWith(saving: true, error: null);
    final repo = ref.read(repositoryProvider);
    final note = s.note.trim().isEmpty ? null : s.note.trim();
    final friendPays = args.friendOwesUser;
    try {
      // From a group: settle inside that group. From the friend page: spread
      // the payment over the groups / non-group the balance actually lives in.
      final fromId = friendPays ? args.friendId : user.id;
      final toId = friendPays ? user.id : args.friendId;
      if (args.groupId != null) {
        if (await repo.openDebtInGroup(args.groupId!, fromId, toId) < args.defaultAmount) return _changed();
        savedId = await repo.recordSettlement(
          groupId: args.groupId,
          fromPersonId: fromId,
          toPersonId: toId,
          amount: s.amount,
          paymentMethod: s.paymentMethod,
          note: note,
        );
      } else {
        FriendBalance? balance;
        for (final f in ref.read(friendsProvider).value ?? const <FriendBalance>[]) {
          if (f.person.id == args.friendId) balance = f;
        }
        final open = settleable(balance?.groupBreakdowns ?? const [], ref.read(removedGroupsProvider).value);
        final net = open.fold<int>(0, (sum, b) => sum + b.net);
        if ((friendPays ? net : -net) < args.defaultAmount) return _changed();
        final ids = await repo.settleUpWithFriend(
          friendId: args.friendId,
          currentUserId: user.id,
          breakdowns: open,
          amount: s.amount,
          friendOwesUser: friendPays,
          paymentMethod: s.paymentMethod,
          note: note,
        );
        savedId = ids.length == 1 ? ids.single : null;
      }
      if (ref.mounted) state = state.copyWith(saving: false);
      return true;
    } catch (_) {
      if (ref.mounted) state = state.copyWith(saving: false, error: 'Failed to record payment');
      return false;
    }
  }

  /// A sync brought in a payment or an expense: less is owed than this page says
  /// (often because the friend recorded the same payment).
  bool _changed() {
    if (ref.mounted) state = state.copyWith(saving: false, error: 'The balance has changed. Go back and try again.');
    return false;
  }
}
