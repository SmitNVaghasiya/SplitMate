// Pure export logic: turns group data into report rows and a CSV string.
// No Flutter imports. Money is int paise and is written with 2 decimals.

import 'models.dart';

/// 12345 -> "123.45", -5 -> "-0.05". No symbol, no grouping.
String exportAmount(int paise) {
  final sign = paise < 0 ? '-' : '';
  final abs = paise.abs();
  return '$sign${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
}

String exportDate(int millis) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  return '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// Currency symbol shown in the app -> ISO code for the currency column.
String currencyCodeFor(String symbol) => switch (symbol) {
      '₹' => 'INR',
      r'$' => 'USD',
      '€' => 'EUR',
      '£' => 'GBP',
      _ => symbol,
    };

/// Quotes a CSV cell when needed. Text cells that start with a formula
/// character get a leading apostrophe so spreadsheets do not run them.
String csvCell(String value, {bool text = true}) {
  var v = value;
  if (text && v.isNotEmpty && '=+-@\t'.contains(v[0])) v = "'$v";
  if (v.contains(',') || v.contains('"') || v.contains('\n') || v.contains('\r')) {
    return '"${v.replaceAll('"', '""')}"';
  }
  return v;
}

class ExportPerson {
  const ExportPerson(this.id, this.name);
  final String id;
  final String name;
}

class ExportExpenseRow {
  const ExportExpenseRow({
    required this.group,
    required this.dateMillis,
    required this.description,
    required this.category,
    required this.amount,
    required this.paidBy,
    required this.shares,
    required this.note,
  });
  final String group;
  final int dateMillis;
  final String description;
  final String category;
  final int amount;
  final String paidBy;
  final Map<String, int> shares; // person id -> paise
  final String note;
}

class ExportSettlementRow {
  const ExportSettlementRow({
    required this.group,
    required this.dateMillis,
    required this.from,
    required this.to,
    required this.amount,
    required this.method,
    required this.note,
  });
  final String group;
  final int dateMillis;
  final String from;
  final String to;
  final int amount;
  final String method;
  final String note;
}

/// net > 0: the person is owed money; net < 0: the person owes.
class ExportMemberTotal {
  const ExportMemberTotal({
    required this.name,
    required this.paid,
    required this.share,
    required this.settledOut,
    required this.settledIn,
  });
  final String name;
  final int paid;
  final int share;
  final int settledOut; // paid to others in settlements
  final int settledIn; // received in settlements
  int get net => paid - share + settledOut - settledIn;
}

class ExportReport {
  const ExportReport({
    required this.title,
    required this.currency,
    required this.people,
    required this.expenses,
    required this.settlements,
    required this.totals,
    this.fromMillis,
    this.toMillis,
  });

  final String title;
  final String currency; // ISO code or symbol
  final List<ExportPerson> people;
  final List<ExportExpenseRow> expenses;
  final List<ExportSettlementRow> settlements;
  final List<ExportMemberTotal> totals;
  final int? fromMillis;
  final int? toMillis;

  int get expenseTotal => expenses.fold(0, (s, e) => s + e.amount);
  bool get isEmpty => expenses.isEmpty && settlements.isEmpty;

  String get fileBaseName {
    final slug = title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return 'splitmate-${slug.isEmpty ? 'export' : slug}';
  }

  String toCsv() {
    final out = StringBuffer();
    void row(List<String> cells) => out.write('${cells.join(',')}\r\n');

    row([
      'group', 'date', 'description', 'category', 'amount', 'currency', 'paid by',
      for (final p in people) csvCell('${p.name} share'),
      'note',
    ]);
    for (final e in expenses) {
      row([
        csvCell(e.group),
        exportDate(e.dateMillis),
        csvCell(e.description),
        csvCell(e.category),
        exportAmount(e.amount),
        csvCell(currency),
        csvCell(e.paidBy),
        for (final p in people) exportAmount(e.shares[p.id] ?? 0),
        csvCell(e.note),
      ]);
    }

    out.write('\r\n');
    row(['group', 'date', 'from', 'to', 'amount', 'currency', 'method', 'note']);
    for (final s in settlements) {
      row([
        csvCell(s.group),
        exportDate(s.dateMillis),
        csvCell(s.from),
        csvCell(s.to),
        exportAmount(s.amount),
        csvCell(currency),
        csvCell(s.method),
        csvCell(s.note),
      ]);
    }

    out.write('\r\n');
    row(['member', 'paid', 'share', 'net', 'currency']);
    for (final t in totals) {
      row([
        csvCell(t.name),
        exportAmount(t.paid),
        exportAmount(t.share),
        exportAmount(t.net),
        csvCell(currency),
      ]);
    }
    return out.toString();
  }
}

/// Builds one report from one or more groups. People are matched by id.
ExportReport buildExportReport(
  List<GroupDetailData> groups, {
  required String title,
  required String currency,
}) {
  final people = <String, Person>{};
  final paid = <String, int>{};
  final share = <String, int>{};
  final out = <String, int>{};
  final inn = <String, int>{};
  final expenses = <ExportExpenseRow>[];
  final settlements = <ExportSettlementRow>[];

  void see(Person p) => people.putIfAbsent(p.id, () => p);
  void add(Map<String, int> m, String id, int v) => m[id] = (m[id] ?? 0) + v;

  for (final g in groups) {
    g.members.forEach(see); // stable column order: members first, not data order
    for (final e in g.expenses) {
      see(e.payer);
      final payers = e.participants.where((p) => p.paidAmount > 0).toList();
      if (payers.isEmpty) {
        add(paid, e.payer.id, e.amount);
      } else {
        for (final p in payers) {
          add(paid, p.person.id, p.paidAmount);
        }
      }
      final shares = <String, int>{};
      for (final p in e.participants) {
        see(p.person);
        if (p.shareAmount != 0) {
          shares[p.person.id] = (shares[p.person.id] ?? 0) + p.shareAmount;
          add(share, p.person.id, p.shareAmount);
        }
      }
      expenses.add(ExportExpenseRow(
        group: g.groupName,
        dateMillis: e.dateMillis,
        description: e.description,
        category: e.category,
        amount: e.amount,
        paidBy: payers.isEmpty
            ? e.payer.displayName
            : payers.map((p) => p.person.displayName).join(' + '),
        shares: shares,
        note: e.note ?? '',
      ));
    }
    for (final s in g.settlements) {
      see(s.fromPerson);
      see(s.toPerson);
      add(out, s.fromPerson.id, s.amount);
      add(inn, s.toPerson.id, s.amount);
      settlements.add(ExportSettlementRow(
        group: g.groupName,
        dateMillis: s.dateMillis,
        from: s.fromPerson.displayName,
        to: s.toPerson.displayName,
        amount: s.amount,
        method: s.paymentMethod,
        note: s.note ?? '',
      ));
    }
  }

  expenses.sort((a, b) => a.dateMillis.compareTo(b.dateMillis));
  settlements.sort((a, b) => a.dateMillis.compareTo(b.dateMillis));

  final dates = [...expenses.map((e) => e.dateMillis), ...settlements.map((s) => s.dateMillis)]
    ..sort();
  final list = people.values.toList();
  return ExportReport(
    title: title,
    currency: currency,
    people: [for (final p in list) ExportPerson(p.id, p.displayName)],
    expenses: expenses,
    settlements: settlements,
    totals: [
      for (final p in list)
        ExportMemberTotal(
          name: p.displayName,
          paid: paid[p.id] ?? 0,
          share: share[p.id] ?? 0,
          settledOut: out[p.id] ?? 0,
          settledIn: inn[p.id] ?? 0,
        ),
    ],
    fromMillis: dates.isEmpty ? null : dates.first,
    toMillis: dates.isEmpty ? null : dates.last,
  );
}
