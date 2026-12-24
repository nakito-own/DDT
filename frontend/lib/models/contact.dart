enum ContactDirectoryKind { folder, addressList, directory }

enum ContactDirectoryGroup { personal, lists, catalog, organization }

enum ContactPersonaType { person, room, distributionList, unknown }

class ContactDirectory {
  const ContactDirectory({
    required this.id,
    required this.name,
    required this.kind,
    required this.group,
    this.readOnly = true,
    this.totalCount = 0,
    this.priority = 0,
  });

  final String id;
  final String name;
  final ContactDirectoryKind kind;
  final ContactDirectoryGroup group;
  final bool readOnly;
  final int totalCount;
  final int priority;

  String get key => '${kind.name}:$id';

  ContactDirectory copyWith({int? totalCount}) {
    return ContactDirectory(
      id: id,
      name: name,
      kind: kind,
      group: group,
      readOnly: readOnly,
      totalCount: totalCount ?? this.totalCount,
      priority: priority,
    );
  }
}

class ContactPhone {
  const ContactPhone({required this.number, this.type, this.normalized});

  final String number;
  final String? type;
  final String? normalized;

  String get label {
    return switch ((type ?? '').toLowerCase()) {
      'mobile' => 'Мобильный',
      'business' => 'Рабочий',
      'home' => 'Домашний',
      'businessfax' || 'fax' => 'Факс',
      _ => 'Телефон',
    };
  }
}

class ContactAddress {
  const ContactAddress({
    this.street,
    this.city,
    this.state,
    this.country,
    this.postalCode,
  });

  final String? street;
  final String? city;
  final String? state;
  final String? country;
  final String? postalCode;

  String get formatted {
    return [street, city, state, postalCode, country]
        .whereType<String>()
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .join(', ');
  }

  bool get isEmpty => formatted.isEmpty;
}

class Contact {
  const Contact({
    required this.id,
    required this.displayName,
    required this.emails,
    required this.phones,
    this.personaType = ContactPersonaType.person,
    this.title,
    this.department,
    this.company,
    this.office,
    this.adObjectId,
    this.givenName,
    this.surname,
    this.addresses = const [],
    this.notes = const [],
    this.detailLoaded = false,
  });

  final String id;
  final String displayName;
  final List<String> emails;
  final List<String> phones;
  final ContactPersonaType personaType;
  final String? title;
  final String? department;
  final String? company;
  final String? office;
  final String? adObjectId;
  final String? givenName;
  final String? surname;
  final List<ContactAddress> addresses;
  final List<String> notes;
  final bool detailLoaded;

  String? get primaryEmail => emails.isEmpty ? null : emails.first;

  String get subtitle {
    final parts = [
      if ((title ?? '').trim().isNotEmpty) title!.trim(),
      if ((department ?? '').trim().isNotEmpty) department!.trim(),
      if ((company ?? '').trim().isNotEmpty) company!.trim(),
      if ((office ?? '').trim().isNotEmpty) office!.trim(),
    ];
    if (parts.isNotEmpty) return parts.join(' · ');
    return primaryEmail ?? '';
  }

  String get typeLabel {
    return switch (personaType) {
      ContactPersonaType.person => 'Сотрудник',
      ContactPersonaType.room => 'Переговорная',
      ContactPersonaType.distributionList => 'Список рассылки',
      ContactPersonaType.unknown => 'Контакт',
    };
  }

  Contact copyWith({
    String? displayName,
    List<String>? emails,
    List<String>? phones,
    ContactPersonaType? personaType,
    String? title,
    String? department,
    String? company,
    String? office,
    String? adObjectId,
    String? givenName,
    String? surname,
    List<ContactAddress>? addresses,
    List<String>? notes,
    bool? detailLoaded,
  }) {
    return Contact(
      id: id,
      displayName: displayName ?? this.displayName,
      emails: emails ?? this.emails,
      phones: phones ?? this.phones,
      personaType: personaType ?? this.personaType,
      title: title ?? this.title,
      department: department ?? this.department,
      company: company ?? this.company,
      office: office ?? this.office,
      adObjectId: adObjectId ?? this.adObjectId,
      givenName: givenName ?? this.givenName,
      surname: surname ?? this.surname,
      addresses: addresses ?? this.addresses,
      notes: notes ?? this.notes,
      detailLoaded: detailLoaded ?? this.detailLoaded,
    );
  }

  factory Contact.fromJson(Map<String, dynamic> json) {
    return Contact(
      id: json['id'] as String,
      displayName: json['display_name'] as String? ?? 'Без имени',
      emails: (json['emails'] as List<dynamic>? ?? [])
          .map((item) => item as String)
          .toList(),
      phones: (json['phones'] as List<dynamic>? ?? [])
          .map((item) => item as String)
          .toList(),
    );
  }
}

class ContactOrgPerson {
  const ContactOrgPerson({
    required this.id,
    required this.displayName,
    this.email,
    this.title,
    this.adObjectId,
  });

  final String id;
  final String displayName;
  final String? email;
  final String? title;
  final String? adObjectId;
}

class ContactOrganization {
  const ContactOrganization({
    this.manager,
    this.managementChain = const [],
    this.peers = const [],
    this.directReports = const [],
  });

  final ContactOrgPerson? manager;
  final List<ContactOrgPerson> managementChain;
  final List<ContactOrgPerson> peers;
  final List<ContactOrgPerson> directReports;

  bool get isEmpty =>
      manager == null &&
      managementChain.isEmpty &&
      peers.isEmpty &&
      directReports.isEmpty;
}

class ContactFindResult {
  const ContactFindResult({
    required this.people,
    required this.total,
    required this.offset,
  });

  final List<Contact> people;
  final int total;
  final int offset;

  bool get hasMore => offset + people.length < total;
}
