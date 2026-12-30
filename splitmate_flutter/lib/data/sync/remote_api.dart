// The server side of sync, behind an interface so SyncService is tested against
// an in-memory fake. Only SupabaseRemoteApi knows about supabase_flutter.

import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Why a remote call failed. SyncService retries `network` and `server`.
/// `refused`: the database rules don't allow this row (I was removed from its group).
enum RemoteFailure { network, server, auth, refused, other }

class RemoteException implements Exception {
  const RemoteException(this.kind, [this.detail = '']);

  final RemoteFailure kind;
  final String detail;

  bool get retryable => kind == RemoteFailure.network || kind == RemoteFailure.server;

  @override
  String toString() => 'RemoteException($kind, $detail)';
}

/// Keyset position for pulling: rows with updated_at >= [updatedAt] when
/// [afterKey] is empty, otherwise rows strictly after (updated_at, key columns).
class PullCursor {
  const PullCursor(this.updatedAt, [this.afterKey = const []]);

  final String updatedAt; // ISO-8601, server clock
  final List<String> afterKey;
}

class RemoteProfile {
  const RemoteProfile({this.email, this.personId});

  final String? email;
  final String? personId;
}

class InvitePreview {
  const InvitePreview({required this.groupId, required this.name, required this.unclaimed});

  final String groupId;
  final String name;
  final List<({String id, String name})> unclaimed;
}

abstract class RemoteApi {
  /// Auth uid of the signed-in user, null when signed out.
  String? get userId;

  /// Upserts rows (remote column names) by primary key; stale rows are skipped
  /// by the server's last-write-wins trigger.
  Future<void> upsert(String table, List<Map<String, dynamic>> rows);

  /// Rows ordered by (updated_at, key columns), at most [limit]. [keyColumns]
  /// are the table's primary key columns.
  Future<List<Map<String, dynamic>>> pull(
    String table, {
    required List<String> keyColumns,
    PullCursor? cursor,
    required int limit,
  });

  Future<RemoteProfile?> myProfile();
  Future<void> setProfilePerson(String personId);
  Future<InvitePreview> previewGroup(String code);

  /// Joins (or claims [personId] in) the group; returns the group id. Null: I was
  /// removed from it before, so the members are asked first.
  Future<String?> joinGroup(String code, String personId, String? displayName);

  /// Requests to groups I'm in that wait for an answer, and all of my own.
  Future<List<Map<String, dynamic>>> groupRequests();

  /// Hands an [entry] over to a group I was removed from ([kind]: expense or
  /// settlement). Answers a status, and the group's version of an entry it already has.
  Future<Map<String, dynamic>> offerEntry(
      String groupId, String kind, Map<String, dynamic> entry, List<Map<String, dynamic>> parts);

  /// Yes or no to a request. Returns the status it has now: the first answer counts.
  Future<String> answerRequest(String id, {required bool accept});
}

class SupabaseRemoteApi implements RemoteApi {
  SupabaseRemoteApi(this._client);

  final SupabaseClient _client;

  @override
  String? get userId => _client.auth.currentUser?.id;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on SocketException catch (e) {
      throw RemoteException(RemoteFailure.network, '$e');
    } on TimeoutException catch (e) {
      throw RemoteException(RemoteFailure.network, '$e');
    } on AuthRetryableFetchException catch (e) {
      throw RemoteException(RemoteFailure.network, '$e');
    } on AuthException catch (e) {
      throw RemoteException(RemoteFailure.auth, e.message);
    } on PostgrestException catch (e) {
      final code = e.code ?? '';
      if (code.length == 3 && code.startsWith('5')) throw RemoteException(RemoteFailure.server, e.message);
      if (code == 'PGRST301' || code == '401') throw RemoteException(RemoteFailure.auth, e.message);
      if (code == '42501') throw RemoteException(RemoteFailure.refused, e.message);
      throw RemoteException(RemoteFailure.other, e.message);
    } on RemoteException {
      rethrow;
    } catch (e) {
      // http ClientException and friends: no connection.
      if (e.runtimeType.toString().contains('ClientException')) {
        throw RemoteException(RemoteFailure.network, '$e');
      }
      throw RemoteException(RemoteFailure.other, '$e');
    }
  }

  @override
  Future<void> upsert(String table, List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) return Future.value();
    return _guard(() async {
      await _client.from(table).upsert(rows, onConflict: _keyOf(table));
    });
  }

  static String _keyOf(String table) => table == 'group_members' ? 'group_id,person_id' : 'id';

  @override
  Future<List<Map<String, dynamic>>> pull(
    String table, {
    required List<String> keyColumns,
    PullCursor? cursor,
    required int limit,
  }) {
    return _guard(() async {
      var query = _client.from(table).select();
      if (cursor != null) {
        final t = cursor.updatedAt;
        if (cursor.afterKey.isEmpty) {
          query = query.gte('updated_at', t);
        } else {
          // (updated_at, k1, k2..) > (t, a1, a2..) written as an OR of equal-prefix terms.
          final terms = ['updated_at.gt.$t'];
          for (var i = 0; i < keyColumns.length; i++) {
            final eq = [
              'updated_at.eq.$t',
              for (var j = 0; j < i; j++) '${keyColumns[j]}.eq.${cursor.afterKey[j]}',
            ];
            terms.add('and(${eq.join(',')},${keyColumns[i]}.gt.${cursor.afterKey[i]})');
          }
          query = query.or(terms.join(','));
        }
      }
      final ordered = query.order('updated_at', ascending: true);
      var withKeys = ordered;
      for (final k in keyColumns) {
        withKeys = withKeys.order(k, ascending: true);
      }
      final rows = await withKeys.limit(limit);
      return [for (final r in rows) Map<String, dynamic>.from(r)];
    });
  }

  @override
  Future<RemoteProfile?> myProfile() {
    return _guard(() async {
      final uid = userId;
      if (uid == null) return null;
      final row = await _client.from('profiles').select('email, person_id').eq('id', uid).maybeSingle();
      if (row == null) return null;
      return RemoteProfile(email: row['email'] as String?, personId: row['person_id'] as String?);
    });
  }

  @override
  Future<void> setProfilePerson(String personId) {
    return _guard(() async {
      final uid = userId;
      if (uid == null) return;
      await _client.from('profiles').update({'person_id': personId}).eq('id', uid);
    });
  }

  @override
  Future<InvitePreview> previewGroup(String code) {
    return _guard(() async {
      final res = await _client.rpc('preview_group', params: {'p_code': code});
      final map = Map<String, dynamic>.from(res as Map);
      final list = (map['unclaimed'] as List? ?? const []);
      return InvitePreview(
        groupId: map['group_id'] as String,
        name: map['name'] as String,
        unclaimed: [
          for (final u in list) (id: (u as Map)['id'] as String, name: u['display_name'] as String),
        ],
      );
    });
  }

  @override
  Future<String?> joinGroup(String code, String personId, String? displayName) {
    return _guard(() async {
      final res = await _client.rpc('join_group', params: {
        'p_code': code,
        'p_person_id': personId,
        'p_display_name': displayName,
      });
      return res as String?;
    });
  }

  @override
  Future<List<Map<String, dynamic>>> groupRequests() {
    return _guard(() async {
      final rows = await _client
          .from('group_requests')
          .select()
          .or('status.eq.pending,owner_id.eq.$userId')
          .order('created_at', ascending: true);
      return [for (final r in rows) Map<String, dynamic>.from(r)];
    });
  }

  @override
  Future<Map<String, dynamic>> offerEntry(
      String groupId, String kind, Map<String, dynamic> entry, List<Map<String, dynamic>> parts) {
    return _guard(() async {
      final res = await _client.rpc('offer_entry',
          params: {'p_group': groupId, 'p_kind': kind, 'p_entry': entry, 'p_parts': parts});
      return Map<String, dynamic>.from(res as Map);
    });
  }

  @override
  Future<String> answerRequest(String id, {required bool accept}) {
    return _guard(() async =>
        await _client.rpc('answer_request', params: {'p_id': id, 'p_accept': accept}) as String);
  }
}
