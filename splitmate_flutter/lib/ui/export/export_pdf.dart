// Renders an ExportReport as a simple A4 PDF. Inter is bundled so the rupee
// sign prints (the pdf package's default fonts lack it).

import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../domain/export_builder.dart';

Future<Uint8List> buildExportPdf(ExportReport r, {required String symbol}) async {
  final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Bold.ttf'));
  final doc = pw.Document(theme: pw.ThemeData.withFont(base: regular, bold: bold));

  String money(int paise) => '${paise < 0 ? '-' : ''}$symbol${exportAmount(paise.abs())}';
  final range = r.fromMillis == null
      ? 'No activity'
      : '${exportDate(r.fromMillis!)} to ${exportDate(r.toMillis!)}';

  pw.Widget table(List<String> head, List<List<String>> rows, {Set<int> right = const {}}) {
    return pw.TableHelper.fromTextArray(
      headers: head,
      data: rows,
      headerStyle: pw.TextStyle(font: bold, fontSize: 9),
      cellStyle: const pw.TextStyle(fontSize: 9),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
      cellAlignments: {for (final i in right) i: pw.Alignment.centerRight},
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
    );
  }

  pw.Widget heading(String s) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
        child: pw.Text(s, style: pw.TextStyle(font: bold, fontSize: 12)),
      );

  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    build: (_) => [
      pw.Text(r.title, style: pw.TextStyle(font: bold, fontSize: 20)),
      pw.SizedBox(height: 4),
      pw.Text('$range  |  ${r.currency}  |  Total spent ${money(r.expenseTotal)}',
          style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
      heading('Totals per member'),
      table(
        ['Member', 'Paid', 'Share', 'Net (+ is owed)'],
        [
          for (final t in r.totals) [t.name, money(t.paid), money(t.share), money(t.net)],
        ],
        right: {1, 2, 3},
      ),
      heading('Expenses'),
      if (r.expenses.isEmpty)
        pw.Text('No expenses.', style: const pw.TextStyle(fontSize: 9))
      else
        table(
          ['Date', 'Description', 'Category', 'Paid by', 'Amount'],
          [
            for (final e in r.expenses)
              [exportDate(e.dateMillis), e.description, e.category, e.paidBy, money(e.amount)],
          ],
          right: {4},
        ),
      heading('Settlements'),
      if (r.settlements.isEmpty)
        pw.Text('No settlements.', style: const pw.TextStyle(fontSize: 9))
      else
        table(
          ['Date', 'From', 'To', 'Method', 'Amount'],
          [
            for (final s in r.settlements)
              [exportDate(s.dateMillis), s.from, s.to, s.method, money(s.amount)],
          ],
          right: {4},
        ),
    ],
  ));
  return doc.save();
}
