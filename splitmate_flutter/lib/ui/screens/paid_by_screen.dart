// "Choose payer" / "Enter paid amounts" sub-steps of Add Expense (D24).
// Pushed with a fullscreen MaterialPageRoute, not a go_router path (D30).

import 'package:material_ui/material_ui.dart';

import '../../domain/balance_engine.dart';
import '../../domain/models.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';

class PaidByResult {
  const PaidByResult.single(this.payerId) : paidAmounts = const {};
  const PaidByResult.multiple(this.paidAmounts) : payerId = null;

  final String? payerId;
  final Map<String, int> paidAmounts; // paise
}

class PaidByScreen extends StatelessWidget {
  const PaidByScreen({
    super.key,
    required this.people,
    required this.totalAmount,
    required this.currentSinglePayerId,
    required this.currentPaidAmounts,
  });

  final List<Person> people;
  final int totalAmount; // paise
  final String currentSinglePayerId;
  final Map<String, int> currentPaidAmounts;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final tokens = context.tokens;

    return Scaffold(
      backgroundColor: tokens.bg,
      body: SafeArea(
        child: Column(
          children: [
            _header(context, textTheme, title: 'Choose payer', showCheck: false),
            SizedBox(
              height: 100,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                scrollDirection: Axis.horizontal,
                itemCount: people.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final person = people[index];
                  final name = person.isCurrentUser ? 'You' : person.displayName;
                  return Semantics(
                    button: true,
                    label: 'Paid by $name',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.of(context).pop(PaidByResult.single(person.id)),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 56, maxWidth: 80),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            UserAvatar.person(person),
                            const SizedBox(height: 4),
                            Text(
                              name,
                              style: TextStyle(color: tokens.text2, fontSize: 11),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Divider(color: tokens.border, height: 1),
            Expanded(
              child: ListView(
                children: [
                  for (final person in people)
                    ListTile(
                      leading: UserAvatar.person(person),
                      title: Text(
                        person.isCurrentUser ? 'You' : person.displayName,
                        style: TextStyle(color: tokens.text),
                      ),
                      onTap: () => Navigator.of(context).pop(PaidByResult.single(person.id)),
                    ),
                  ListTile(
                    leading: Icon(Icons.groups, color: tokens.text2),
                    title: Text('Multiple people', style: TextStyle(color: tokens.text)),
                    onTap: () async {
                      final result = await Navigator.of(context).push<PaidByResult>(
                        MaterialPageRoute(
                          fullscreenDialog: true,
                          builder: (_) => _EnterPaidAmountsScreen(
                            people: people,
                            totalAmount: totalAmount,
                            initialPaidAmounts: currentPaidAmounts,
                          ),
                        ),
                      );
                      if (result != null && context.mounted) Navigator.of(context).pop(result);
                    },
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

Widget _header(BuildContext context, TextTheme textTheme, {required String title, required bool showCheck, VoidCallback? onCheck, bool checkEnabled = true}) {
  final tokens = context.tokens;
  return Material(
    color: tokens.surface,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            tooltip: 'Back',
            icon: Icon(Icons.arrow_back, color: tokens.text),
          ),
          Expanded(
            child: Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, color: tokens.text)),
          ),
          if (showCheck)
            IconButton(
              onPressed: checkEnabled ? onCheck : null,
              tooltip: 'Done',
              icon: Icon(Icons.check, color: checkEnabled ? tokens.brand : tokens.text3),
            ),
        ],
      ),
    ),
  );
}

class _EnterPaidAmountsScreen extends StatefulWidget {
  const _EnterPaidAmountsScreen({
    required this.people,
    required this.totalAmount,
    required this.initialPaidAmounts,
  });

  final List<Person> people;
  final int totalAmount;
  final Map<String, int> initialPaidAmounts;

  @override
  State<_EnterPaidAmountsScreen> createState() => _EnterPaidAmountsScreenState();
}

class _EnterPaidAmountsScreenState extends State<_EnterPaidAmountsScreen> {
  final Map<String, TextEditingController> _controllers = {};

  TextEditingController _controllerFor(String personId) {
    return _controllers.putIfAbsent(personId, () {
      final initial = widget.initialPaidAmounts[personId];
      final controller = TextEditingController(text: initial != null && initial > 0 ? paiseToInputText(initial) : '');
      controller.addListener(() => setState(() {}));
      return controller;
    });
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  int _paidBy(String personId) => parsePaise(_controllerFor(personId).text) ?? 0;

  Map<String, int> get _paidAmounts => {for (final p in widget.people) p.id: _paidBy(p.id)};

  int get _remaining => BalanceEngine.validateExactSplit(widget.totalAmount, _paidAmounts);

  int get _paidTotal => widget.totalAmount - _remaining;

  bool get _isValid => _remaining == 0;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final tokens = context.tokens;
    return Scaffold(
      backgroundColor: tokens.bg,
      body: SafeArea(
        child: Column(
          children: [
            _header(
              context,
              textTheme,
              title: 'Enter paid amounts',
              showCheck: true,
              checkEnabled: _isValid,
              onCheck: () {
                final paidAmounts = {
                  for (final p in widget.people)
                    if (_paidBy(p.id) > 0) p.id: _paidBy(p.id),
                };
                Navigator.of(context).pop(PaidByResult.multiple(paidAmounts));
              },
            ),
            Expanded(
              child: ListView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  for (final person in widget.people)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Row(
                        children: [
                          UserAvatar.person(person),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              person.isCurrentUser ? 'You' : person.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: tokens.text),
                            ),
                          ),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 128,
                            child: TextField(
                              controller: _controllerFor(person.id),
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              inputFormatters: [AmountInputFormatter()],
                              textAlign: TextAlign.right,
                              style: TextStyle(color: tokens.text, fontFeatures: const [FontFeature.tabularFigures()]),
                              decoration: InputDecoration(
                                prefixText: '$currencySymbol ',
                                hintText: '0.00',
                                isDense: true,
                                constraints: const BoxConstraints(minHeight: 48),
                                enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: tokens.border)),
                                focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: tokens.brand)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
              color: tokens.surface,
              child: Column(
                children: [
                  Text(
                    '${money(_paidTotal)} of ${money(widget.totalAmount)}',
                    textAlign: TextAlign.center,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: tokens.text,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isValid
                        ? '${money(_remaining)} left'
                        : _remaining > 0
                            ? '${money(_remaining)} left — not fully assigned'
                            : '${money(_remaining)} more than the total',
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall?.copyWith(color: _isValid ? tokens.brand : tokens.danger),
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
