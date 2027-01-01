// "Add to SpendWise": hands a link from spendwise_link.dart to the SpendWise 2 app. Android only.

import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

const spendwiseChannel = MethodChannel('splitmate/spendwise');

bool _offered(Uri? link) => link != null && defaultTargetPlatform == TargetPlatform.android;

Future<void> _open(ScaffoldMessengerState messenger, Uri link) async {
  if (await spendwiseChannel.invokeMethod<bool>('open', '$link') ?? false) return;
  messenger.showSnackBar(const SnackBar(content: Text('SpendWise 2 is not installed on this phone')));
}

/// The button of a "saved" SnackBar; null when there is nothing to send.
SnackBarAction? spendwiseAction(ScaffoldMessengerState messenger, Uri? link) {
  if (!_offered(link)) return null;
  // A SnackBar button never wraps by itself: with large text one line does not fit 360 wide.
  final large = MediaQuery.textScalerOf(messenger.context).scale(14) > 16;
  return SnackBarAction(
    label: large ? 'Add to\nSpendWise' : 'Add to SpendWise',
    onPressed: () => _open(messenger, link!),
  );
}

/// A "saved" SnackBar that stays long enough to tap its button.
SnackBar savedSnackBar(String text, SnackBarAction? action) => SnackBar(
      content: Text(text),
      duration: Duration(seconds: action == null ? 4 : 6),
      // Flutter keeps a snackbar with a button until tapped unless told not to.
      persist: false,
      action: action,
    );

/// The row on a saved expense or payment.
class SpendwiseRow extends StatelessWidget {
  const SpendwiseRow({super.key, required this.link});

  final Uri? link;

  @override
  Widget build(BuildContext context) {
    if (!_offered(link)) return const SizedBox.shrink();
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Material(
        color: tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: tokens.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _open(ScaffoldMessenger.of(context), link!),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Icon(Icons.account_balance_wallet_outlined, color: tokens.brand),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Add to SpendWise',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(color: tokens.text),
                    ),
                  ),
                  Icon(Icons.chevron_right, color: tokens.text3),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
