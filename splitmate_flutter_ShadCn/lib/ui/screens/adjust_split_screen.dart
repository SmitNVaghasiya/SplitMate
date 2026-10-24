// "Adjust split" full-screen page (D25): 5 tabs — Equally, Unequally, By
// percentages, By shares, By adjustment. All money math goes through
// BalanceEngine.computeShares; this file only renders/collects form input.
// Pushed with a fullscreen MaterialPageRoute, not a go_router path (D30).

import 'package:flutter/material.dart';

import '../../domain/balance_engine.dart';
import '../../domain/models.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';

class AdjustSplitResult {
  const AdjustSplitResult({
    required this.splitType,
    required this.participantIds,
    this.exactAmounts = const {},
    this.percentages = const {},
    this.shareUnits = const {},
    this.adjustments = const {},
  });

  final String splitType;
  final List<String> participantIds;
  final Map<String, double> exactAmounts;
  final Map<String, double> percentages;
  final Map<String, double> shareUnits;
  final Map<String, double> adjustments;
}

class AdjustSplitScreen extends StatefulWidget {
  const AdjustSplitScreen({
    super.key,
    required this.people,
    required this.totalAmount,
    required this.initialSplitType,
    required this.initialEqualParticipantIds,
    required this.initialExactAmounts,
    required this.initialPercentages,
    required this.initialShareUnits,
    required this.initialAdjustments,
  });

  final List<Person> people;
  final double totalAmount;
  final String initialSplitType;
  final List<String> initialEqualParticipantIds;
  final Map<String, double> initialExactAmounts;
  final Map<String, double> initialPercentages;
  final Map<String, double> initialShareUnits;
  final Map<String, double> initialAdjustments;

  @override
  State<AdjustSplitScreen> createState() => _AdjustSplitScreenState();
}

const _tabTypes = ['EQUAL', 'EXACT', 'PERCENTAGE', 'SHARES', 'ADJUSTMENT'];
const _tabLabels = ['Equally', 'Unequally', 'By percentages', 'By shares', 'By adjustment'];

class _AdjustSplitScreenState extends State<AdjustSplitScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final Map<String, bool> _equalChecked;
  final Map<String, TextEditingController> _exactControllers = {};
  final Map<String, TextEditingController> _percentControllers = {};
  final Map<String, TextEditingController> _shareControllers = {};
  final Map<String, TextEditingController> _adjustControllers = {};

  @override
  void initState() {
    super.initState();
    final initialIndex = _tabTypes.indexOf(widget.initialSplitType).clamp(0, _tabTypes.length - 1);
    _tabController = TabController(length: _tabTypes.length, vsync: this, initialIndex: initialIndex);
    _tabController.addListener(() => setState(() {}));

    final allChecked = widget.initialEqualParticipantIds.isEmpty;
    _equalChecked = {
      for (final p in widget.people)
        p.id: allChecked || widget.initialEqualParticipantIds.contains(p.id),
    };
    for (final p in widget.people) {
      _exact(p.id).text = _fmt(widget.initialExactAmounts[p.id]);
      _percent(p.id).text = _fmt(widget.initialPercentages[p.id]);
      _shares(p.id).text = _fmtInt(widget.initialShareUnits[p.id]);
      _adjust(p.id).text = _fmt(widget.initialAdjustments[p.id]);
    }
  }

  String _fmt(double? v) => (v == null || v == 0) ? '' : v.toStringAsFixed(2);
  String _fmtInt(double? v) => (v == null || v == 0) ? '' : v.toStringAsFixed(0);

  TextEditingController _exact(String id) => _exactControllers.putIfAbsent(id, () => TextEditingController()..addListener(() => setState(() {})));
  TextEditingController _percent(String id) => _percentControllers.putIfAbsent(id, () => TextEditingController()..addListener(() => setState(() {})));
  TextEditingController _shares(String id) => _shareControllers.putIfAbsent(id, () => TextEditingController()..addListener(() => setState(() {})));
  TextEditingController _adjust(String id) => _adjustControllers.putIfAbsent(id, () => TextEditingController()..addListener(() => setState(() {})));

  @override
  void dispose() {
    _tabController.dispose();
    for (final c in [..._exactControllers.values, ..._percentControllers.values, ..._shareControllers.values, ..._adjustControllers.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, double> get _exactAmounts => {for (final p in widget.people) p.id: double.tryParse(_exact(p.id).text) ?? 0.0};
  Map<String, double> get _percentages => {for (final p in widget.people) p.id: double.tryParse(_percent(p.id).text) ?? 0.0};
  Map<String, double> get _shareUnits => {for (final p in widget.people) p.id: double.tryParse(_shares(p.id).text) ?? 0.0};
  Map<String, double> get _adjustments => {for (final p in widget.people) p.id: double.tryParse(_adjust(p.id).text) ?? 0.0};

  List<String> get _equalIds => widget.people.where((p) => _equalChecked[p.id] == true).map((p) => p.id).toList();

  bool get _isValid {
    switch (_tabTypes[_tabController.index]) {
      case 'EQUAL':
        return _equalIds.isNotEmpty;
      case 'EXACT':
        return BalanceEngine.validateExactSplit(widget.totalAmount, _exactAmounts).abs() < 0.01;
      case 'PERCENTAGE':
        return BalanceEngine.validatePercentageSplit(_percentages).abs() < 0.01;
      case 'SHARES':
        return _shareUnits.values.fold(0.0, (a, b) => a + b) > 0;
      case 'ADJUSTMENT':
        final sum = _adjustments.values.fold(0.0, (a, b) => a + b);
        return sum <= widget.totalAmount + 0.01;
      default:
        return false;
    }
  }

  void _confirm() {
    final type = _tabTypes[_tabController.index];
    Navigator.of(context).pop(AdjustSplitResult(
      splitType: type,
      participantIds: type == 'EQUAL' ? _equalIds : widget.people.map((p) => p.id).toList(),
      exactAmounts: _exactAmounts,
      percentages: _percentages,
      shareUnits: _shareUnits,
      adjustments: _adjustments,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final tokens = context.tokens;
    return Scaffold(
      backgroundColor: tokens.canvas,
      body: SafeArea(
        child: Column(
          children: [
            Material(
              color: tokens.surface,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.arrow_back, color: tokens.textPrimary),
                    ),
                    Expanded(
                      child: Text('Adjust split', style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                    ),
                    IconButton(
                      key: const Key('adjustSplitConfirm'),
                      onPressed: _isValid ? _confirm : null,
                      icon: Icon(Icons.check, color: _isValid ? tokens.brand : tokens.textMuted),
                    ),
                  ],
                ),
              ),
            ),
            Material(
              color: tokens.surface,
              child: TabBar(
                controller: _tabController,
                isScrollable: true,
                labelColor: tokens.brand,
                unselectedLabelColor: tokens.textSecondary,
                indicatorColor: tokens.brand,
                tabs: [for (final label in _tabLabels) Tab(text: label)],
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _equalTab(textTheme),
                  _exactTab(textTheme),
                  _percentTab(textTheme),
                  _sharesTab(textTheme),
                  _adjustmentTab(textTheme),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabScaffold(TextTheme textTheme, {required String title, required String hint, required List<Widget> rows, required Widget footer}) {
    final tokens = context.tokens;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
          child: Column(
            children: [
              Text(title, style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(hint, textAlign: TextAlign.center, style: textTheme.bodySmall?.copyWith(color: tokens.textSecondary)),
            ],
          ),
        ),
        Expanded(child: ListView(children: rows)),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14),
          color: tokens.surface,
          child: footer,
        ),
      ],
    );
  }

  Widget _equalTab(TextTheme textTheme) {
    final tokens = context.tokens;
    final perPerson = _equalIds.isEmpty ? 0.0 : BalanceEngine.roundToTwoDecimals(widget.totalAmount / _equalIds.length);
    final allChecked = widget.people.every((p) => _equalChecked[p.id] == true);
    return _tabScaffold(
      textTheme,
      title: 'Split equally',
      hint: 'Select which people owe an equal share.',
      rows: [
        for (final person in widget.people)
          CheckboxListTile(
            value: _equalChecked[person.id] == true,
            onChanged: (v) => setState(() => _equalChecked[person.id] = v ?? false),
            activeColor: tokens.brand,
            tileColor: _equalChecked[person.id] == true ? tokens.brandLight : null,
            title: Text(person.isCurrentUser ? 'You' : person.displayName),
            secondary: UserAvatar.person(person),
          ),
      ],
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Column(
            children: [
              Text('${money(perPerson)}/person',
                  style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, fontFeatures: const [FontFeature.tabularFigures()])),
              Text('(${_equalIds.length} people)', style: textTheme.bodySmall?.copyWith(color: tokens.textSecondary)),
            ],
          ),
          Row(
            children: [
              const Text('All'),
              Checkbox(
                value: allChecked,
                activeColor: tokens.brand,
                onChanged: (v) => setState(() {
                  for (final p in widget.people) {
                    _equalChecked[p.id] = v ?? false;
                  }
                }),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _exactTab(TextTheme textTheme) {
    final tokens = context.tokens;
    final assigned = _exactAmounts.values.fold(0.0, (a, b) => a + b);
    final remaining = BalanceEngine.validateExactSplit(widget.totalAmount, _exactAmounts);
    final isBalanced = remaining.abs() < 0.01;
    return _tabScaffold(
      textTheme,
      title: 'Split unequally',
      hint: 'Enter the exact amount that each person owes.',
      rows: [
        for (final person in widget.people)
          ListTile(
            leading: UserAvatar.person(person),
            title: Text(person.isCurrentUser ? 'You' : person.displayName),
            trailing: SizedBox(width: 100, child: _moneyField(_exact(person.id))),
          ),
      ],
      footer: Column(
        children: [
          Text('${money(assigned)} of ${money(widget.totalAmount)}',
              style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, fontFeatures: const [FontFeature.tabularFigures()])),
          Text(isBalanced ? '${money(remaining.abs())} left' : '${money(remaining.abs())} left — not fully assigned',
              style: textTheme.bodySmall?.copyWith(color: isBalanced ? tokens.brand : tokens.oweText)),
        ],
      ),
    );
  }

  Widget _percentTab(TextTheme textTheme) {
    final tokens = context.tokens;
    final totalPct = _percentages.values.fold(0.0, (a, b) => a + b);
    final remaining = BalanceEngine.validatePercentageSplit(_percentages);
    final isBalanced = remaining.abs() < 0.01;
    final computed = BalanceEngine.computeShares(
      splitType: 'PERCENTAGE',
      totalAmount: widget.totalAmount,
      participantIds: widget.people.map((p) => p.id).toList(),
      percentages: _percentages,
    );
    return _tabScaffold(
      textTheme,
      title: 'Split by percentages',
      hint: "Enter the percentage split that's fair for your situation.",
      rows: [
        for (final person in widget.people)
          ListTile(
            leading: UserAvatar.person(person),
            title: Text(person.isCurrentUser ? 'You' : person.displayName),
            subtitle: Text(money(computed[person.id] ?? 0.0),
                style: TextStyle(color: tokens.textMuted, fontFeatures: const [FontFeature.tabularFigures()])),
            trailing: SizedBox(width: 80, child: _moneyField(_percent(person.id), suffix: '%')),
          ),
      ],
      footer: Column(
        children: [
          Text('${_pctFmt(totalPct)}% of 100%',
              style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, fontFeatures: const [FontFeature.tabularFigures()])),
          Text(isBalanced ? '${_pctFmt(remaining.abs())}% left' : '${_pctFmt(remaining.abs())}% left — not fully assigned',
              style: textTheme.bodySmall?.copyWith(color: isBalanced ? tokens.brand : tokens.oweText)),
        ],
      ),
    );
  }

  Widget _sharesTab(TextTheme textTheme) {
    final tokens = context.tokens;
    final totalShares = _shareUnits.values.fold(0.0, (a, b) => a + b);
    final computed = BalanceEngine.computeShares(
      splitType: 'SHARES',
      totalAmount: widget.totalAmount,
      participantIds: widget.people.map((p) => p.id).toList(),
      shareUnits: _shareUnits,
    );
    return _tabScaffold(
      textTheme,
      title: 'Split by shares',
      hint: 'Enter the number of shares that each person owes.',
      rows: [
        for (final person in widget.people)
          ListTile(
            leading: UserAvatar.person(person),
            title: Text(person.isCurrentUser ? 'You' : person.displayName),
            subtitle: Text(money(computed[person.id] ?? 0.0),
                style: TextStyle(color: tokens.textMuted, fontFeatures: const [FontFeature.tabularFigures()])),
            trailing: SizedBox(width: 80, child: _moneyField(_shares(person.id), decimal: false, key: Key('sharesField_${person.id}'))),
          ),
      ],
      footer: Text('${_pctFmt(totalShares)} total shares',
          style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, fontFeatures: const [FontFeature.tabularFigures()])),
    );
  }

  Widget _adjustmentTab(TextTheme textTheme) {
    final tokens = context.tokens;
    final computed = BalanceEngine.computeShares(
      splitType: 'ADJUSTMENT',
      totalAmount: widget.totalAmount,
      participantIds: widget.people.map((p) => p.id).toList(),
      adjustments: _adjustments,
    );
    return _tabScaffold(
      textTheme,
      title: 'Split by adjustment',
      hint: 'Adjustments are added to an equal split of the remainder.',
      rows: [
        for (final person in widget.people)
          ListTile(
            leading: UserAvatar.person(person),
            title: Text(person.isCurrentUser ? 'You' : person.displayName),
            subtitle: Text(money(computed[person.id] ?? 0.0),
                style: TextStyle(color: tokens.textMuted, fontFeatures: const [FontFeature.tabularFigures()])),
            trailing: SizedBox(width: 100, child: _moneyField(_adjust(person.id), allowNegative: true)),
          ),
      ],
      footer: Text('Adjustments are added to an equal split of the remainder',
          textAlign: TextAlign.center,
          style: textTheme.bodySmall?.copyWith(color: tokens.textSecondary)),
    );
  }

  String _pctFmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  Widget _moneyField(TextEditingController controller, {String? suffix, bool decimal = true, bool allowNegative = false, Key? key}) {
    final tokens = context.tokens;
    return TextField(
      key: key,
      controller: controller,
      textAlign: TextAlign.right,
      style: TextStyle(fontFeatures: const [FontFeature.tabularFigures()]),
      keyboardType: TextInputType.numberWithOptions(decimal: decimal, signed: allowNegative),
      decoration: InputDecoration(
        prefixText: suffix == null ? '₹ ' : null,
        suffixText: suffix,
        hintText: '0',
        isDense: true,
        enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: tokens.border)),
        focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: tokens.brand)),
      ),
    );
  }
}
