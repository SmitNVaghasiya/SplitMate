// Group invites. Pure Dart so it is easy to test. Two payload kinds:
//  - v1 (offline): a snapshot of name, type, icon and member names/phones. No
//    expenses; the joiner gets a local copy.
//  - v2 (signed in): just the server invite code. The joiner joins the real
//    group through the join_group RPC and syncs everything.

import 'dart:convert';

class InviteMember {
  const InviteMember({required this.name, this.phone});

  final String name;
  final String? phone;
}

class GroupInvite {
  const GroupInvite({
    required this.name,
    required this.type,
    required this.icon,
    required this.members,
  });

  final String name;
  final String type;
  final String icon;
  final List<InviteMember> members;
}

const inviteVersion = 1;
const inviteScheme = 'splitmate';
const inviteHost = 'join';
// Keeps the QR scannable; a QR at low error correction holds ~2900 chars.
const inviteMaxPayloadLength = 1800;
const inviteMaxMembers = 30;

/// Base64url JSON, or null when the snapshot is too large for a QR code.
String? encodeGroupInvite(GroupInvite invite) {
  final json = <String, dynamic>{
    'v': inviteVersion,
    'name': invite.name,
    'type': invite.type,
    'icon': invite.icon,
    'members': [
      for (final m in invite.members)
        {'name': m.name, if (m.phone != null && m.phone!.isNotEmpty) 'phone': m.phone},
    ],
  };
  final payload = base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return payload.length > inviteMaxPayloadLength ? null : payload;
}

/// Null for anything that is not a valid v1 invite.
GroupInvite? decodeGroupInvite(String? payload) {
  if (payload == null) return null;
  final p = payload.trim();
  if (p.isEmpty || p.length > inviteMaxPayloadLength) return null;
  try {
    final padded = p.padRight((p.length + 3) ~/ 4 * 4, '=');
    final json = jsonDecode(utf8.decode(base64Url.decode(padded)));
    if (json is! Map || json['v'] != inviteVersion) return null;
    final name = json['name'];
    final type = json['type'];
    final icon = json['icon'];
    final rawMembers = json['members'];
    if (name is! String || name.trim().isEmpty) return null;
    if (type is! String || icon is! String || rawMembers is! List) return null;
    if (rawMembers.length > inviteMaxMembers) return null;
    final members = <InviteMember>[];
    for (final m in rawMembers) {
      if (m is! Map) return null;
      final mName = m['name'];
      final phone = m['phone'];
      if (mName is! String || mName.trim().isEmpty) return null;
      if (phone != null && phone is! String) return null;
      members.add(InviteMember(name: mName.trim(), phone: phone as String?));
    }
    return GroupInvite(name: name.trim(), type: type, icon: icon, members: members);
  } catch (_) {
    return null;
  }
}

const serverInviteVersion = 2;
final _bareCode = RegExp(r'^[A-Za-z0-9]{12,32}$');

/// Base64url JSON {"v":2,"code":...}.
String encodeServerInvite(String code) =>
    base64Url.encode(utf8.encode(jsonEncode({'v': serverInviteVersion, 'code': code}))).replaceAll('=', '');

/// The server invite code from a v2 payload (or a bare code typed by hand), upper
/// case; null for anything else, v1 snapshots included.
String? decodeServerInvite(String? payload) {
  if (payload == null) return null;
  final p = payload.trim();
  if (p.isEmpty || p.length > inviteMaxPayloadLength) return null;
  try {
    final padded = p.padRight((p.length + 3) ~/ 4 * 4, '=');
    final json = jsonDecode(utf8.decode(base64Url.decode(padded)));
    if (json is Map && json['v'] == serverInviteVersion) {
      final code = json['code'];
      return code is String && _bareCode.hasMatch(code.trim()) ? code.trim().toUpperCase() : null;
    }
  } catch (_) {
    // Not base64 JSON; fall through to the plain-code check.
  }
  return _bareCode.hasMatch(p) ? p.toUpperCase() : null;
}

String inviteLink(String payload) => '$inviteScheme://$inviteHost?d=$payload';

/// Accepts a full invite link, a "/join?d=" location, or the bare payload.
String? extractInvitePayload(String input) {
  final text = input.trim();
  if (text.isEmpty) return null;
  final uri = Uri.tryParse(text);
  final d = uri?.queryParameters['d'];
  if (d != null && d.isNotEmpty) return d;
  return text.contains(RegExp(r'[\s:/?]')) ? null : text;
}
