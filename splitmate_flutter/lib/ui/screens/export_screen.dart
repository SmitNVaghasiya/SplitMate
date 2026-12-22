// Export screen: pick scope (this group / all) and format (CSV / PDF), then
// share the generated file through the system share sheet.

import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../providers/export_providers.dart';
import '../../providers/settings_providers.dart';
import '../export/export_pdf.dart';
import '../theme/tokens.dart';
import '../widgets/shared_widgets.dart';

class ExportScreen extends ConsumerStatefulWidget {
  const ExportScreen({super.key, this.groupId});

  final String? groupId;

  @override
  ConsumerState<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends ConsumerState<ExportScreen> {
  bool _thisGroup = true;
  bool _pdf = false;
  bool _busy = false;
  String? _error;

  String? get _scopeId => widget.groupId != null && _thisGroup ? widget.groupId : null;

  Future<void> _export() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = _scopeId;
      ref.invalidate(exportReportProvider(id));
      final report = await ref.read(exportReportProvider(id).future);
      if (report.isEmpty) {
        setState(() => _error = 'Nothing to export yet. Add an expense first.');
        return;
      }
      final Uint8List bytes;
      if (_pdf) {
        bytes = await buildExportPdf(report, symbol: ref.read(currencySymbolProvider));
      } else {
        // BOM so Excel reads UTF-8 names correctly.
        bytes = Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(report.toCsv())]);
      }
      final name = '${report.fileBaseName}.${_pdf ? 'pdf' : 'csv'}';
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(bytes, mimeType: _pdf ? 'application/pdf' : 'text/csv', name: name)],
        fileNameOverrides: [name],
        subject: report.title,
      ));
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not create the export. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;

    Widget label(String s) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(s, style: text.titleSmall),
        );

    return Scaffold(
      backgroundColor: t.bg,
      body: SafeArea(
        child: Column(
          children: [
            SplitMateTopBar(title: 'Export', onBack: () => context.pop()),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  if (widget.groupId != null) ...[
                    label('What to export'),
                    RadioGroup<bool>(
                      groupValue: _thisGroup,
                      onChanged: (v) => setState(() => _thisGroup = v ?? true),
                      child: Column(
                        children: [
                          RadioListTile<bool>(
                            value: true,
                            activeColor: t.brand,
                            title: Text('This group', style: TextStyle(color: t.text)),
                          ),
                          RadioListTile<bool>(
                            value: false,
                            activeColor: t.brand,
                            title: Text('All groups', style: TextStyle(color: t.text)),
                          ),
                        ],
                      ),
                    ),
                  ],
                  label('Format'),
                  RadioGroup<bool>(
                    groupValue: _pdf,
                    onChanged: (v) => setState(() => _pdf = v ?? false),
                    child: Column(
                      children: [
                        RadioListTile<bool>(
                          value: false,
                          activeColor: t.brand,
                          title: Text('CSV spreadsheet', style: TextStyle(color: t.text)),
                          subtitle: Text('Opens in Excel or Google Sheets',
                              style: TextStyle(color: t.text2)),
                        ),
                        RadioListTile<bool>(
                          value: true,
                          activeColor: t.brand,
                          title: Text('PDF report', style: TextStyle(color: t.text)),
                          subtitle: Text('Totals, expenses and settlements',
                              style: TextStyle(color: t.text2)),
                        ),
                      ],
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Text(_error!, style: TextStyle(color: t.danger)),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                    child: SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: _busy ? null : _export,
                        style: FilledButton.styleFrom(
                          backgroundColor: t.brand,
                          foregroundColor: t.onBrand,
                          disabledBackgroundColor: t.border,
                          disabledForegroundColor: t.text3,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: _busy
                            ? SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2.5, color: t.text3),
                              )
                            : const Text('Export'),
                      ),
                    ),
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
