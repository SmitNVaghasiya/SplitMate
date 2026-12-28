// Phone contacts for the "With you and:" picker and the add-person dialog.
//
// Uses flutter_contacts ^2.5.0. API surface used here:
//   FlutterContacts.permissions.request(PermissionType.read) -> Future<PermissionStatus>
//   FlutterContacts.getAll(properties: {...}) -> Future<List<Contact>>
//   Contact.displayName (String?), Contact.phones (List<Phone>), Phone.number (String)

import 'package:flutter_contacts/flutter_contacts.dart';

class DeviceContact {
  const DeviceContact({required this.name, required this.phone});

  final String name;
  // Raw number as stored on the phone; the repository normalizes it.
  final String phone;
}

// Cached for the app session so re-opening the picker doesn't re-request
// permission or re-read the contacts DB every time.
List<DeviceContact>? _cache;

// Contacts that have a phone number. Asks for read-only permission on first
// call and returns an empty list (never throws) if permission is denied or
// anything goes wrong reading the device's contacts.
Future<List<DeviceContact>> loadDeviceContacts() async {
  final cached = _cache;
  if (cached != null) return cached;

  try {
    final status = await FlutterContacts.permissions.request(PermissionType.read);
    // Not cached: the permission can be given later in the phone's settings.
    if (status != PermissionStatus.granted) return const [];

    final contacts = await FlutterContacts.getAll(
      properties: {ContactProperty.name, ContactProperty.phone},
    );

    final result = <DeviceContact>[];
    for (final contact in contacts) {
      final name = contact.displayName?.trim() ?? '';
      if (name.isEmpty || contact.phones.isEmpty) continue;
      result.add(DeviceContact(name: name, phone: contact.phones.first.number));
    }

    _cache = result;
    return result;
  } catch (_) {
    return const [];
  }
}
