// What someone removed from a group asks of it: to join again, or to add an
// entry they made before their phone knew about the removal (SM-51).

enum GroupRequestKind {
  join,
  expense,
  settlement,

  /// An edit or delete of an entry the group already has. Never taken over, only shown to its author.
  change,
}

enum GroupRequestStatus { pending, added, refused }

class GroupRequest {
  const GroupRequest({
    required this.id,
    required this.groupId,
    required this.personId,
    required this.mine,
    required this.kind,
    required this.status,
    this.description,
    this.amount = 0,
    this.deleted = false,
  });

  final String id;
  final String groupId;

  /// Who asks.
  final String personId;

  /// Asked by the account on this phone.
  final bool mine;
  final GroupRequestKind kind;
  final GroupRequestStatus status;
  final String? description; // expenses only
  final int amount; // paise
  final bool deleted; // a change that deletes the entry

  bool get pending => status == GroupRequestStatus.pending;

  /// Row of the server's group_requests table.
  static GroupRequest fromRemote(Map<String, dynamic> r, {required String? myUid}) {
    final entry = r['entry'] as Map? ?? const {};
    return GroupRequest(
      id: r['id'] as String,
      groupId: r['group_id'] as String,
      personId: r['person_id'] as String,
      mine: r['owner_id'] == myUid,
      kind: GroupRequestKind.values.byName(r['kind'] as String),
      status: GroupRequestStatus.values.byName(r['status'] as String),
      description: entry['description'] as String?,
      amount: (entry['amount'] as num?)?.toInt() ?? 0,
      deleted: entry['deleted_at'] != null,
    );
  }
}
