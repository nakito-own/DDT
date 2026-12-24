import '../models/contact.dart';

List<ContactDirectory> directoriesFromPeopleFilters(dynamic json) {
  final raw = json is List
      ? json
      : (asMap(json)?['Items'] ?? asMap(json)?['Filters']);
  if (raw is! List) return const [];

  final directories = <ContactDirectory>[];
  for (final entry in raw) {
    final map = asMap(entry);
    if (map == null) continue;
    final folder = asMap(map['FolderId']);
    final id = folder?['Id']?.toString() ?? '';
    if (id.isEmpty) continue;
    final type = folder?['__type']?.toString() ?? '';
    final kind = type.contains('AddressListId') || _looksLikeAddressListId(id)
        ? ContactDirectoryKind.addressList
        : ContactDirectoryKind.folder;
    final priority = (map['SortGroupPriority'] as num?)?.toInt() ?? 0;
    directories.add(
      ContactDirectory(
        id: id,
        name: map['DisplayName']?.toString() ?? 'Без имени',
        kind: kind,
        group: _groupFor(kind, priority, map['DisplayName']?.toString() ?? ''),
        readOnly: map['IsReadOnly'] == true,
        totalCount: (map['TotalCount'] as num?)?.toInt() ?? 0,
        priority: priority,
      ),
    );
  }
  directories.sort((left, right) {
    final group = left.group.index.compareTo(right.group.index);
    if (group != 0) return group;
    final priority = left.priority.compareTo(right.priority);
    if (priority != 0) return priority;
    return left.name.toLowerCase().compareTo(right.name.toLowerCase());
  });
  return directories;
}

List<ContactDirectory> directoriesFromPersonalLists(dynamic json) {
  final mapping = asMap(json)?['PersonListsMapping'];
  if (mapping is! List) return const [];
  final directories = <ContactDirectory>[];
  for (final entry in mapping) {
    final map = asMap(entry);
    if (map == null) continue;
    final folder = asMap(map['FolderId']) ?? asMap(map['Id']);
    final id =
        folder?['Id']?.toString() ??
        map['FolderId']?.toString() ??
        map['Id']?.toString() ??
        '';
    if (id.isEmpty) continue;
    directories.add(
      ContactDirectory(
        id: id,
        name:
            map['DisplayName']?.toString() ??
            map['Name']?.toString() ??
            'Список',
        kind: ContactDirectoryKind.folder,
        group: ContactDirectoryGroup.lists,
        readOnly: false,
        totalCount: (map['TotalCount'] as num?)?.toInt() ?? 0,
        priority: 50,
      ),
    );
  }
  return directories;
}

ContactFindResult contactsFromFindPeople(
  Map<String, dynamic> json, {
  required int offset,
}) {
  final body = asMap(json['Body']) ?? json;
  final raw = body['ResultSet'];
  final people = <Contact>[];
  if (raw is List) {
    for (final entry in raw) {
      final map = asMap(entry);
      if (map == null) continue;
      final contact = contactFromPersona(map);
      if (contact.id.isEmpty) continue;
      people.add(contact);
    }
  }
  final total =
      (body['TotalNumberOfPeopleInView'] as num?)?.toInt() ??
      (offset + people.length);
  return ContactFindResult(people: people, total: total, offset: offset);
}

Contact contactFromPersona(Map<String, dynamic> persona) {
  final emails = _personaEmails(persona);
  final phones = _personaPhones(persona);
  return Contact(
    id: asMap(persona['PersonaId'])?['Id'] as String? ?? '',
    displayName: _nonEmpty(persona['DisplayName']) ?? 'Без имени',
    emails: emails,
    phones: phones.map((phone) => phone.number).toList(),
    personaType: _personaType(persona['PersonaTypeString']?.toString()),
    title: _nonEmpty(persona['Title']),
    department: _nonEmpty(persona['Department']),
    company: _nonEmpty(persona['CompanyName']),
    office: _firstOffice(persona),
    adObjectId: _nonEmpty(persona['ADObjectId']),
    givenName: _nonEmpty(persona['GivenName']),
    surname: _nonEmpty(persona['Surname']),
    addresses: _personaAddresses(persona),
  );
}

Contact contactFromGetPersona(Map<String, dynamic> json) {
  final persona =
      asMap(asMap(json['Body'])?['Persona']) ?? asMap(json['Persona']);
  if (persona == null) {
    throw Exception('OWA не вернул карточку контакта');
  }
  return contactFromPersona(persona).copyWith(detailLoaded: true);
}

List<String> notesFromPersona(dynamic json) {
  final root = asMap(json);
  final persona = asMap(root?['PersonaWithNotes']) ?? root;
  final bodies = persona?['BodiesArray'];
  if (bodies is! List) return const [];
  final notes = <String>[];
  for (final entry in bodies) {
    final value = asMap(asMap(entry)?['Value']);
    final text = value?['Value']?.toString().trim() ?? '';
    if (text.isNotEmpty) notes.add(text);
  }
  return notes;
}

ContactOrganization organizationFromOwa(dynamic json) {
  final map = asMap(json) ?? const <String, dynamic>{};
  return ContactOrganization(
    manager: _orgPerson(map['Manager']),
    managementChain: _orgPeople(map['ManagementChain']),
    peers: _orgPeople(map['Peers']),
    directReports: _orgPeople(map['DirectReports']),
  );
}

bool _looksLikeAddressListId(String id) {
  return RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  ).hasMatch(id);
}

ContactDirectoryGroup _groupFor(
  ContactDirectoryKind kind,
  int priority,
  String name,
) {
  if (kind == ContactDirectoryKind.folder) {
    return ContactDirectoryGroup.personal;
  }
  if (priority >= 1010) return ContactDirectoryGroup.organization;
  return ContactDirectoryGroup.catalog;
}

ContactPersonaType _personaType(String? raw) {
  return switch ((raw ?? '').toLowerCase()) {
    'person' => ContactPersonaType.person,
    'room' => ContactPersonaType.room,
    'distributionlist' ||
    'publicdl' ||
    'privatedl' => ContactPersonaType.distributionList,
    _ => ContactPersonaType.unknown,
  };
}

List<String> _personaEmails(Map<String, dynamic> persona) {
  final values = <String>[];
  void add(String? email) {
    final value = email?.trim() ?? '';
    if (value.isEmpty) return;
    if (values.any((item) => item.toLowerCase() == value.toLowerCase())) {
      return;
    }
    values.add(value);
  }

  add(asMap(persona['EmailAddress'])?['EmailAddress'] as String?);
  final raw = persona['EmailAddresses'];
  if (raw is List) {
    for (final entry in raw) {
      add(asMap(entry)?['EmailAddress'] as String?);
    }
  }
  final attributed = persona['Emails1Array'];
  if (attributed is List) {
    for (final entry in attributed) {
      add(asMap(asMap(entry)?['Value'])?['EmailAddress'] as String?);
    }
  }
  return values;
}

List<ContactPhone> _personaPhones(Map<String, dynamic> persona) {
  final phones = <ContactPhone>[];
  void addFrom(dynamic raw) {
    if (raw is! List) return;
    for (final entry in raw) {
      final value = asMap(asMap(entry)?['Value']) ?? asMap(entry);
      final number =
          _nonEmpty(value?['Number']) ?? _nonEmpty(value?['PhoneNumber']);
      if (number == null) continue;
      if (phones.any((phone) => phone.number == number)) continue;
      phones.add(
        ContactPhone(
          number: number,
          type: value?['Type']?.toString(),
          normalized: _nonEmpty(value?['NormalizedNumber']),
        ),
      );
    }
  }

  addFrom(persona['MobilePhonesArray']);
  addFrom(persona['BusinessPhonesArray']);
  addFrom(persona['HomePhonesArray']);
  addFrom(persona['BusinessPhoneNumbersArray']);
  if (phones.isEmpty) {
    for (final number in _stringListCompat(
      persona['PhoneNumbers'] ?? persona['PhoneNumber'],
    )) {
      phones.add(ContactPhone(number: number));
    }
  }
  return phones;
}

List<ContactAddress> _personaAddresses(Map<String, dynamic> persona) {
  final addresses = <ContactAddress>[];
  void addFrom(dynamic raw) {
    if (raw is! List) return;
    for (final entry in raw) {
      final value = asMap(asMap(entry)?['Value']) ?? asMap(entry);
      if (value == null) continue;
      final address = ContactAddress(
        street: _nonEmpty(value['Street']),
        city: _nonEmpty(value['City']),
        state: _nonEmpty(value['State']),
        country: _nonEmpty(value['Country']),
        postalCode: _nonEmpty(value['PostalCode']),
      );
      if (!address.isEmpty) addresses.add(address);
    }
  }

  addFrom(persona['BusinessAddressesArray']);
  addFrom(persona['HomeAddressesArray']);
  return addresses;
}

String? _firstOffice(Map<String, dynamic> persona) {
  final raw = persona['OfficeLocationsArray'] ?? persona['OfficeLocations'];
  if (raw is List) {
    for (final entry in raw) {
      final value = asMap(entry)?['Value'] ?? entry;
      final text = _nonEmpty(value);
      if (text != null) return text;
    }
  }
  return _nonEmpty(persona['OfficeLocation']);
}

List<ContactOrgPerson> _orgPeople(dynamic raw) {
  if (raw is! List) return const [];
  return [
    for (final entry in raw)
      if (_orgPerson(entry) != null) _orgPerson(entry)!,
  ];
}

ContactOrgPerson? _orgPerson(dynamic raw) {
  final map = asMap(raw);
  if (map == null) return null;
  final id = asMap(map['PersonaId'])?['Id'] as String? ?? '';
  final name = _nonEmpty(map['DisplayName']);
  if (id.isEmpty && name == null) return null;
  return ContactOrgPerson(
    id: id,
    displayName: name ?? 'Без имени',
    email: _nonEmpty(asMap(map['EmailAddress'])?['EmailAddress']),
    title: _nonEmpty(map['Title']),
    adObjectId: _nonEmpty(map['ADObjectId']),
  );
}

String? _nonEmpty(dynamic value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

Map<String, dynamic>? asMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return value.map((key, item) => MapEntry('$key', item));
  return null;
}

List<String> _stringListCompat(dynamic raw) {
  if (raw is String && raw.trim().isNotEmpty) return [raw.trim()];
  if (raw is! List) {
    final single = asMap(raw);
    final value =
        _nonEmpty(single?['EmailAddress']) ??
        _nonEmpty(single?['Number']) ??
        _nonEmpty(single?['PhoneNumber']);
    return value == null ? const [] : [value];
  }
  return [
    for (final entry in raw)
      if (entry is String && entry.trim().isNotEmpty)
        entry.trim()
      else if (_nonEmpty(asMap(entry)?['EmailAddress']) != null)
        _nonEmpty(asMap(entry)?['EmailAddress'])!
      else if (_nonEmpty(asMap(entry)?['Number']) != null)
        _nonEmpty(asMap(entry)?['Number'])!,
  ];
}
