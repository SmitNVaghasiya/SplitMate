// "Adjust split" full-screen page (D25): 5 tabs — Equally, Unequally, By
// percentages, By shares, By adjustment. All money math goes through
// BalanceEngine.computeShares; this file only renders/collects form input.
// Pushed with a fullscreen MaterialPageRoute, not a go_router path (D30).

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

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
  final Map<String, int> exactAmounts; // paise
  final Map<String, double> percentages;
  final Map<String, double> shareUnits;
  final Map<String, int> adjustments; // paise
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
  final int totalAmount; // paise
  final String initialSplitType;
  final List<String> initialEqualParticipantIds;
  final Map<String, int> initialExactAmounts;
  final Map<String, double> initialPercentages;
  final Map<String, double> initialShareUnits;
  final Map<String, int> initialAdjustments;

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
      _exact(p.id).text = _paiseText(widget.initialExactAmounts[p.id]);
      _percent(p.id).text = _fmt(widget.initialPercentages[p.id]);
      _shares(p.id).text = _fmtUnits(widget.initialShareUnits[p.id]);
      _adjust(p.id).text = _paiseText(widget.initialAdjustments[p.id]);
    }
  }

  String _paiseText(int? v) => (v == null || v == 0) ? '' : paiseToInputText(v);
  String _fmt(double? v) => (v == null || v == 0) ? '' : v.toStringAsFixed(2);
  // Keeps "1.5": rounding it here would change the split on the next Done.
  String _fmtUnits(double? v) => (v == null || v == 0) ? '' : _pctFmt(v);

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

  Map<String, int> get _exactAmounts => {for (final p in widget.people) p.id: parsePaise(_exact(p.id).text) ?? 0};
  // Some keyboards type a comma for the decimal point.
  double _number(String text) => double.tryParse(text.replaceAll(',', '.')) ?? 0.0;
  Map<String, double> get _percentages => {for (final p in widget.people) p.id: _number(_percent(p.id).text)};
  Map<String, double> get _shareUnits => {for (final p in widget.people) p.id: _number(_shares(p.id).text)};
  Map<String, int> get _adjustments => {for (final p in widget.people) p.id: _signedPaise(_adjust(p.id).text)};

  int _signedPaise(String text) =>
      text.startsWith('-') ? -(parsePaise(text.substring(1)) ?? 0) : parsePaise(text) ?? 0;
  double get _totalShareUnits => _shareUnits.values.fold(0.0, (a, b) => a + b);

  List<String> get _equalIds => widget.people.where((p) => _equalChecked[p.id] == true).map((p) => p.id).toList();

  /// Adjustments can be negative, but nobody may end up below zero.
  bool get _adjustmentValid =>
      BalanceEngine.validateExactSplit(widget.totalAmount, _adjustments) >= 0 &&
      BalanceEngine.computeShares(
        splitType: 'ADJUSTMENT',
        totalAmount: widget.totalAmount,
        participantIds: widget.people.map((p) => p.id).toList(),
        adjustments: _adjustments,
      ).values.every((v) => v >= 0);

  bool get _isValid {
    switch (_tabTypes[_tabController.index]) {
      case 'EQUAL':
        return _equalIds.isNotEmpty;
      case 'EXACT':
        return BalanceEngine.validateExactSplit(widget.totalAmount, _exactAmounts) == 0;
      case 'PERCENTAGE':
        return _percentages.values.every((v) => v >= 0) && BalanceEngine.validatePercentageSplit(_percentages) == 0;
      case 'SHARES':
        return _shareUnits.values.every((v) => v >= 0) && _totalShareUnits > 0;
      case 'ADJUSTMENT':
        return _adjustmentValid;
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
      backgroundColor: tokens.bg,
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
                      tooltip: 'Back',
                      icon: Icon(Icons.arrow_back, color: tokens.text),
                    ),
                    Expanded(
                      child: Text('Adjust split',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                    ),
                    IconButton(
                      key: const Key('adjustSplitConfirm'),
                      tooltip: 'Done',
                      onPressed: _isValid ? _confirm : null,
                      icon: Icon(Icons.check, color: _isValid ? tokens.brand : tokens.text3),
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
                unselectedLabelColor: tokens.text2,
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
              Text(hint, textAlign: TextAlign.center, style: textTheme.bodySmall?.copyWith(color: tokens.text2)),
            ],
          ),
        ),
        Expanded(child: ListView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: rows)),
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
    // Shares differ by at most 1 paisa; show the base amount.
    final equalShares = BalanceEngine.calculateEqualSplit(widget.totalAmount, _equalIds).values;
    final perPerson = equalShares.isEmpty ? 0 : equalShares.reduce(math.min);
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
            tileColor: _equalChecked[person.id] == true ? tokens.brandSoft : null,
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
              Text('(${_equalIds.length} people)', style: textTheme.bodySmall?.copyWith(color: tokens.text2)),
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
    final remaining = BalanceEngine.validateExactSplit(widget.totalAmount, _exactAmounts);
    final assigned = widget.totalAmount - remaining;
    final isBalanced = remaining == 0;
    return _tabScaffold(
      textTheme,
      title: 'Split unequally',
      hint: 'Enter the exact amount that each person owes.',
      rows: [
        for (final person in widget.people)
          _personRow(person, _moneyField(_exact(person.id)), 128),
      ],
      footer: Column(
        children: [
          Text('${money(assigned)} of ${money(widget.totalAmount)}',
              style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, fontFeatures: const [FontFeature.tabularFigures()])),
          Text(
              remaining >= 0
                  ? '${money(remaining)} left${isBalanced ? '' : ' — not fully assigned'}'
                  : '${money(remaining)} more than the total',
              style: textTheme.bodySmall?.copyWith(color: isBalanced ? tokens.brand : tokens.danger)),
        ],
      ),
    );
  }

  Widget _percentTab(TextTheme textTheme) {
    final tokens = context.tokens;
    final remaining = BalanceEngine.validatePercentageSplit(_percentages);
    final totalPct = 100 - remaining;
    final isBalanced = remaining == 0;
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
          _personRow(person, _moneyField(_percent(person.id), suffix: '%'), 96, subtitle: money(computed[person.id] ?? 0)),
      ],
      footer: Column(
        children: [
          Text('${_pctFmt(totalPct)}% of 100%',
              style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold, fontFeatures: const [FontFeature.tabularFigures()])),
          Text(
              remaining >= 0
                  ? '${_pctFmt(remaining)}% left${isBalanced ? '' : ' — not fully assigned'}'
                  : '${_pctFmt(-remaining)}% more than 100%',
              style: textTheme.bodySmall?.copyWith(color: isBalanced ? tokens.brand : tokens.danger)),
        ],
      ),
    );
  }

  Widget _sharesTab(TextTheme textTheme) {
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
          _personRow(person, _moneyField(_shares(person.id), decimal: false, key: Key('sharesField_${person.id}')), 96,
              subtitle: money(computed[person.id] ?? 0)),
      ],
      footer: Text('${_pctFmt(_totalShareUnits)} total shares',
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
          _personRow(person, _moneyField(_adjust(person.id), allowNegative: true), 128,
              subtitle: money(computed[person.id] ?? 0)),
      ],
      footer: Text(
          _adjustmentValid
              ? 'Adjustments are added to an equal split of the remainder'
              : 'These adjustments leave someone below zero or add up to more than the total',
          textAlign: TextAlign.center,
          style: textTheme.bodySmall?.copyWith(color: _adjustmentValid ? tokens.text2 : tokens.danger)),
    );
  }

  // Avatar + name (Expanded, ellipsis) + fixed-width input, full-width row.
  Widget _personRow(Person person, Widget field, double fieldWidth, {String? subtitle}) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          UserAvatar.person(person),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(person.isCurrentUser ? 'You' : person.displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (subtitle != null)
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: tokens.text3, fontFeatures: const [FontFeature.tabularFigures()])),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(width: fieldWidth, child: field),
        ],
      ),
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
      // Money fields follow the same rule as every other amount field.
      inputFormatters: suffix == null && decimal ? [AmountInputFormatter(signed: allowNegative)] : null,
      decoration: InputDecoration(
        prefixText: suffix == null && decimal ? '$currencySymbol ' : null,
        suffixText: suffix,
        hintText: '0',
        isDense: true,
        constraints: const BoxConstraints(minHeight: 48),
        enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: tokens.border)),
        focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: tokens.brand)),
      ),
    );
  }
}
