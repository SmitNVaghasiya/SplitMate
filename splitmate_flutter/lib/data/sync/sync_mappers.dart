// Local row <-> remote row conversion. Local SQL column names are already the
// server's snake_case names, so a table spec is just a list of column names.
//
// Differences from the server:
//  - local updated_at  <-> remote client_updated_at (drives last-write-wins);
//  - remote owner_id / updated_at (server clock) are never written locally;
//  - people.is_current_user is per device and never synced;
//  - groups.simplify_debts is 0/1 locally and a boolean remotely.

class SyncTableSpec {
  const SyncTableSpec(
    this.name, {
    required this.sql,
    required this.keyColumns,
    required this.columns,
    this.boolColumns = const {},
  });

  /// Remote table name (also the local one).
  final String name;

  /// Local table identifier as used in SQL ("groups" is quoted).
  final String sql;
  final List<String> keyColumns;

  /// Every synced column (local names), including the three sync columns.
  final List<String> columns;
  final Set<String> boolColumns;
}

const _sync = ['created_at', 'updated_at', 'deleted_at'];

/// Parents first, so a half-finished pull never leaves a child without parent
/// for longer than one run (the server has no foreign keys anyway).
const syncTables = <SyncTableSpec>[
  SyncTableSpec('people', sql: 'people', keyColumns: ['id'], columns: [
    'id', 'display_name', 'avatar_color_hex', 'phone', 'user_id', ..._sync,
  ]),
  SyncTableSpec('groups', sql: '"groups"', keyColumns: ['id'], boolColumns: {'simplify_debts'}, columns: [
    'id', 'name', 'type', 'icon_name', 'invite_code', 'simplify_debts', ..._sync,
  ]),
  SyncTableSpec('group_members', sql: 'group_members', keyColumns: ['group_id', 'person_id'], columns: [
    'group_id', 'person_id', ..._sync,
  ]),
  SyncTableSpec('expenses', sql: 'expenses', keyColumns: ['id'], columns: [
    'id', 'group_id', 'payer_person_id', 'description', 'amount', 'split_type', 'category',
    'date_millis', 'note', ..._sync,
  ]),
  SyncTableSpec('expense_participants', sql: 'expense_participants', keyColumns: ['id'], columns: [
    'id', 'expense_id', 'person_id', 'share_amount', 'percentage', 'paid_amount', 'split_input', ..._sync,
  ]),
  SyncTableSpec('settlements', sql: 'settlements', keyColumns: ['id'], columns: [
    'id', 'group_id', 'from_person_id', 'to_person_id', 'amount', 'payment_method', 'note',
    'date_millis', ..._sync,
  ]),
  SyncTableSpec('expense_comments', sql: 'expense_comments', keyColumns: ['id'], columns: [
    'id', 'expense_id', 'person_id', 'body', ..._sync,
  ]),
  SyncTableSpec('expense_history', sql: 'expense_history', keyColumns: ['id'], columns: [
    'id', 'expense_id', 'person_id', 'action', 'summary', ..._sync,
  ]),
];

/// Local SQL row -> remote map. [myUid]: people.user_id is only sent when it is
/// the caller's own (the server rejects linking another user on insert and
/// ignores changes on update, so omitting it is both safe and required).
Map<String, dynamic> toRemote(SyncTableSpec spec, Map<String, Object?> local, {String? myUid}) {
  final out = <String, dynamic>{};
  for (final c in spec.columns) {
    var v = local[c];
    if (c == 'updated_at') {
      out['client_updated_at'] = v;
      continue;
    }
    if (c == 'user_id' && v != myUid) continue;
    if (spec.boolColumns.contains(c) && v != null) v = v == true || v == 1;
    out[c] = v;
  }
  return out;
}

/// Remote map -> local column values in [SyncTableSpec.columns] order. A column
/// missing from the payload becomes null.
List<Object?> fromRemote(SyncTableSpec spec, Map<String, dynamic> remote) {
  return [
    for (final c in spec.columns)
      () {
        final v = remote[c == 'updated_at' ? 'client_updated_at' : c];
        if (v is bool) return v ? 1 : 0;
        return v;
      }(),
  ];
}

/// Position of the key columns in a remote row, for the pull cursor.
List<String> remoteKey(SyncTableSpec spec, Map<String, dynamic> remote) =>
    [for (final k in spec.keyColumns) '${remote[k]}'];
