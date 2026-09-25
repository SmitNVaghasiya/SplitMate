// "Choose payer" / "Enter paid amounts" sub-steps of Add Expense (D24).
// Pushed with a fullscreen MaterialPageRoute, not a go_router path (D30).

import 'package:flutter/material.dart';

import '../../domain/balance_engine.dart';
import '../../domain/models.dart';
import '../theme/colors.dart';
import '../widgets/shared_widgets.dart';

class PaidByResult {
  const PaidByResult.single(this.payerId) : paidAmounts = const {};
  const PaidByResult.multiple(this.paidAmounts) : payerId = null;

  final String? payerId;
  final Map<String, double> paidAmounts;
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
  final double totalAmount;
  final String currentSinglePayerId;
  final Map<String, double> currentPaidAmounts;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        child: Column(
          children: [
            _header(context, textTheme, title: 'Choose payer', showCheck: false),
            SizedBox(
              height: 76,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                scrollDirection: Axis.horizontal,
                itemCount: people.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final person = people[index];
                  return GestureDetector(
                    onTap: () => Navigator.of(context).pop(PaidByResult.single(person.id)),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        UserAvatar(name: person.displayName, backgroundColor: parseHexColor(person.avatarColorHex)),
                        const SizedBox(height: 4),
                        Text(
                          person.isCurrentUser ? 'You' : person.displayName,
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const Divider(color: AppColors.border, height: 1),
            Expanded(
              child: ListView(
                children: [
                  for (final person in people)
                    ListTile(
                      leading: UserAvatar(name: person.displayName, backgroundColor: parseHexColor(person.avatarColorHex)),
                      title: Text(
                        person.isCurrentUser ? 'You' : person.displayName,
                        style: const TextStyle(color: AppColors.textPrimary),
                      ),
                      onTap: () => Navigator.of(context).pop(PaidByResult.single(person.id)),
                    ),
                  ListTile(
                    leading: const Icon(Icons.groups, color: AppColors.textSecondary),
                    title: const Text('Multiple people', style: TextStyle(color: AppColors.textPrimary)),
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
  return Material(
    color: AppColors.surface,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
          ),
          Expanded(
            child: Text(title, style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
          ),
          if (showCheck)
            IconButton(
              onPressed: checkEnabled ? onCheck : null,
              icon: Icon(Icons.check, color: checkEnabled ? AppColors.brand : AppColors.textMuted),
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
  final double totalAmount;
  final Map<String, double> initialPaidAmounts;

  @override
  State<_EnterPaidAmountsScreen> createState() => _EnterPaidAmountsScreenState();
}

class _EnterPaidAmountsScreenState extends State<_EnterPaidAmountsScreen> {
  final Map<String, TextEditingController> _controllers = {};

  TextEditingController _controllerFor(String personId) {
    return _controllers.putIfAbsent(personId, () {
      final initial = widget.initialPaidAmounts[personId];
      final controller = TextEditingController(text: initial != null && initial > 0 ? initial.toStringAsFixed(2) : '');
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

  double get _paidTotal => widget.people.fold(0.0, (sum, p) => sum + (double.tryParse(_controllerFor(p.id).text) ?? 0.0));

  double get _remaining => BalanceEngine.roundToTwoDecimals(widget.totalAmount - _paidTotal);

  bool get _isValid => _remaining.abs() < 0.01;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.canvas,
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
                    if ((double.tryParse(_controllerFor(p.id).text) ?? 0.0) > 0) p.id: double.parse(_controllerFor(p.id).text),
                };
                Navigator.of(context).pop(PaidByResult.multiple(paidAmounts));
              },
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final person in widget.people)
                    ListTile(
                      leading: UserAvatar(name: person.displayName, backgroundColor: parseHexColor(person.avatarColorHex)),
                      title: Text(
                        person.isCurrentUser ? 'You' : person.displayName,
                        style: const TextStyle(color: AppColors.textPrimary),
                      ),
                      trailing: SizedBox(
                        width: 100,
                        child: TextField(
                          controller: _controllerFor(person.id),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          textAlign: TextAlign.right,
                          style: const TextStyle(color: AppColors.textPrimary),
                          decoration: const InputDecoration(
                            prefixText: '₹ ',
                            hintText: '0.00',
                            isDense: true,
                            enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: AppColors.border)),
                            focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: AppColors.brand)),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 16),
              color: AppColors.surface,
              child: Column(
                children: [
                  Text(
                    '₹${formatCurrency(_paidTotal)} of ₹${formatCurrency(widget.totalAmount)}',
                    style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '₹${formatCurrency(_remaining.abs())} left',
                    style: textTheme.bodySmall?.copyWith(color: _isValid ? AppColors.brand : AppColors.oweText),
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
