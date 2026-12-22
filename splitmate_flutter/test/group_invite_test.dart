import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitmate_flutter/domain/group_invite.dart';

void main() {
  const invite = GroupInvite(
    name: 'Goa Trip',
    type: 'Trip',
    icon: 'beach',
    members: [InviteMember(name: 'Asha', phone: '9876543210'), InviteMember(name: 'Ravi \u{1F600}')],
  );

  test('round trip keeps everything, including unicode', () {
    final back = decodeGroupInvite(encodeGroupInvite(invite));
    expect(back, isNotNull);
    expect(back!.name, 'Goa Trip');
    expect(back.type, 'Trip');
    expect(back.icon, 'beach');
    expect(back.members.length, 2);
    expect(back.members[0].phone, '9876543210');
    expect(back.members[1].name, 'Ravi \u{1F600}');
    expect(back.members[1].phone, isNull);
  });

  test('payload is url safe with no padding', () {
    final p = encodeGroupInvite(invite)!;
    expect(p, isNot(contains('=')));
    expect(p, isNot(contains('+')));
    expect(p, isNot(contains('/')));
  });

  test('bad input returns null', () {
    expect(decodeGroupInvite(null), isNull);
    expect(decodeGroupInvite(''), isNull);
    expect(decodeGroupInvite('not base64!!'), isNull);
    expect(decodeGroupInvite('e30'), isNull); // {}
    expect(decodeGroupInvite('W10'), isNull); // []
  });

  test('wrong version or empty name is rejected', () {
    String enc(String json) => encodeRaw(json);
    expect(decodeGroupInvite(enc('{"v":2,"name":"A","type":"t","icon":"i","members":[]}')), isNull);
    expect(decodeGroupInvite(enc('{"v":1,"name":" ","type":"t","icon":"i","members":[]}')), isNull);
    expect(decodeGroupInvite(enc('{"v":1,"name":"A","type":"t","icon":"i","members":[{"name":1}]}')), isNull);
    expect(decodeGroupInvite(enc('{"v":1,"name":"A","type":"t","icon":"i","members":[]}')), isNotNull);
  });

  test('size guard: encode returns null when too large, decode rejects oversize', () {
    final big = GroupInvite(
      name: 'Big',
      type: 'Other',
      icon: 'groups',
      members: [for (var i = 0; i < 100; i++) InviteMember(name: 'Person number $i', phone: '98765432${i % 10}0')],
    );
    expect(encodeGroupInvite(big), isNull);
    expect(decodeGroupInvite('A' * (inviteMaxPayloadLength + 1)), isNull);
  });

  test('extractInvitePayload handles link, location and bare payload', () {
    final p = encodeGroupInvite(invite)!;
    expect(extractInvitePayload(inviteLink(p)), p);
    expect(extractInvitePayload('  /join?d=$p '), p);
    expect(extractInvitePayload(p), p);
    expect(extractInvitePayload('hello world'), isNull);
    expect(extractInvitePayload(''), isNull);
  });
}

String encodeRaw(String json) =>
    base64Url.encode(utf8.encode(json)).replaceAll('=', '');
