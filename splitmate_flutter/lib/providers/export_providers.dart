// Builds the export report for one group (groupId) or all groups (null).

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/export_builder.dart';
import '../domain/models.dart';
import 'providers.dart';
import 'settings_providers.dart';

final exportReportProvider =
    FutureProvider.autoDispose.family<ExportReport, String?>((ref, groupId) async {
  final repo = ref.read(repositoryProvider);
  final currency = currencyCodeFor(ref.read(currencySymbolProvider));

  final ids = groupId != null
      ? [groupId]
      : [for (final g in await repo.groupsWithBalancesStream.first) g.id];
  final details = <GroupDetailData>[];
  for (final id in ids) {
    final d = await repo.getGroupDetailStream(id).first;
    if (d != null) details.add(d);
  }
  final title = groupId != null && details.isNotEmpty ? details.first.groupName : 'All groups';
  return buildExportReport(details, title: title, currency: currency);
});
