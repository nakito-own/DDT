import 'package:ddt_frontend/models/contact.dart';
import 'package:ddt_frontend/services/owa_contacts_parse.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('people filters split personal folders, catalog and organizations', () {
    final directories = directoriesFromPeopleFilters([
      {
        'DisplayName': 'Контакты',
        'FolderId': {'__type': 'FolderId:#Exchange', 'Id': 'folder-contacts'},
        'IsReadOnly': false,
        'SortGroupPriority': 2,
        'TotalCount': 10,
      },
      {
        'DisplayName': 'All Users',
        'FolderId': {
          '__type': 'AddressListId:#Exchange',
          'Id': 'e16e194a-36fb-457f-9d4d-4ce5f74c12b8',
        },
        'IsReadOnly': true,
        'SortGroupPriority': 1002,
      },
      {
        'DisplayName': 'ГКУ Центр организации дорожного движения',
        'FolderId': {'__type': 'AddressListId:#Exchange', 'Id': 'org-codd'},
        'IsReadOnly': true,
        'SortGroupPriority': 1010,
      },
    ]);

    expect(directories, hasLength(3));
    expect(directories[0].group, ContactDirectoryGroup.personal);
    expect(directories[1].group, ContactDirectoryGroup.catalog);
    expect(directories[1].kind, ContactDirectoryKind.addressList);
    expect(directories[2].group, ContactDirectoryGroup.organization);
  });

  test('GUID address list ids stay address lists even without __type', () {
    final directories = directoriesFromPeopleFilters([
      {
        'DisplayName': 'АНО Ведомственная охрана',
        'FolderId': {'Id': 'fa7f2988-fed4-45de-949a-72f8bacd0457'},
        'SortGroupPriority': 1010,
      },
    ]);
    expect(directories.single.kind, ContactDirectoryKind.addressList);
    expect(directories.single.group, ContactDirectoryGroup.organization);
  });

  test('FindPeople keeps persona id, email and company', () {
    final result = contactsFromFindPeople({
      'Body': {
        'TotalNumberOfPeopleInView': 1,
        'ResultSet': [
          {
            'PersonaId': {'Id': 'persona-1'},
            'PersonaTypeString': 'Person',
            'DisplayName': 'Самсонов Максим Владимирович',
            'Title': 'Системный аналитик',
            'CompanyName': 'ГКУ Инфогород',
            'EmailAddress': {
              'EmailAddress': 'SamsonovMV1@it.mos.ru',
              'MailboxType': 'Mailbox',
            },
            'ADObjectId': 'aa7b5b0d-f99a-4ba0-9c22-cf4fb2565fbc',
          },
        ],
      },
    }, offset: 0);

    expect(result.people, hasLength(1));
    expect(result.people.first.id, 'persona-1');
    expect(result.people.first.primaryEmail, 'SamsonovMV1@it.mos.ru');
    expect(result.people.first.company, 'ГКУ Инфогород');
    expect(result.total, 1);
  });

  test('GetPersona reads phones, address and department', () {
    final contact = contactFromGetPersona({
      'Body': {
        'Persona': {
          'PersonaId': {'Id': 'persona-1'},
          'PersonaTypeString': 'Person',
          'DisplayName': 'Самсонов Максим Владимирович',
          'Title': 'Системный аналитик',
          'Department': 'Отдел управления разработкой цифрового двойника',
          'CompanyName': 'ГКУ Инфогород',
          'EmailAddresses': [
            {'EmailAddress': 'SamsonovMV1@it.mos.ru'},
          ],
          'MobilePhonesArray': [
            {
              'Value': {'Number': '+7 (916) 094-02-94', 'Type': 'Mobile'},
            },
          ],
          'BusinessAddressesArray': [
            {
              'Value': {'Street': 'Нижний Сусальный пер., д.5, стр.16'},
            },
          ],
        },
      },
    });

    expect(contact.detailLoaded, isTrue);
    expect(contact.phones, ['+7 (916) 094-02-94']);
    expect(contact.department, contains('цифрового двойника'));
    expect(contact.addresses.single.formatted, contains('Сусальный'));
  });

  test('organization hierarchy keeps manager, chain and peers', () {
    final organization = organizationFromOwa({
      'Manager': {
        'PersonaId': {'Id': 'mgr'},
        'DisplayName': 'Алейникова Валерия Юрьевна',
        'Title': 'Руководитель проектов',
        'EmailAddress': {'EmailAddress': 'AleynikovaVY@it.mos.ru'},
      },
      'ManagementChain': [
        {
          'PersonaId': {'Id': 'chain'},
          'DisplayName': 'Зеленкин Антон Сергеевич',
          'Title': 'Руководитель направления',
        },
      ],
      'Peers': [
        {
          'PersonaId': {'Id': 'peer'},
          'DisplayName': 'Дишкант Елизавета Вячеславовна',
          'Title': 'Администратор проектов',
        },
      ],
      'DirectReports': null,
    });

    expect(organization.manager?.displayName, 'Алейникова Валерия Юрьевна');
    expect(organization.managementChain, hasLength(1));
    expect(organization.peers, hasLength(1));
    expect(organization.directReports, isEmpty);
  });

  test('persona notes keep GAL body text', () {
    final notes = notesFromPersona({
      'PersonaWithNotes': {
        'BodiesArray': [
          {
            'Value': {'BodyType': 'Text', 'Value': 'УЗ создана 19.03.2021'},
          },
        ],
      },
    });
    expect(notes, ['УЗ создана 19.03.2021']);
  });
}
