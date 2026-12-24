import 'package:ddt_frontend/blocs/contacts/contacts_bloc.dart';
import 'package:ddt_frontend/models/contact.dart';
import 'package:ddt_frontend/services/ews_api.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => '/tmp',
        );
    await GetStorage.init('ddt_auth');
  });

  test('loads directories and people from the selected catalog', () async {
    final api = _FakeContactsApi();
    final bloc = ContactsBloc(api: api);
    addTearDown(bloc.close);

    final loaded = bloc.stream.firstWhere(
      (state) => !state.isLoading && state.people.isNotEmpty,
    );
    bloc.add(const ContactsLoadRequested());
    final state = await loaded;

    expect(state.selectedDirectory?.name, 'Контакты');
    expect(state.people.single.displayName, 'Самсонов Максим Владимирович');
    expect(api.findCalls, 1);
  });

  test('opens a persona card with organization structure', () async {
    final api = _FakeContactsApi();
    final bloc = ContactsBloc(api: api);
    addTearDown(bloc.close);

    bloc.add(const ContactsLoadRequested());
    await bloc.stream.firstWhere((state) => state.people.isNotEmpty);

    final detailed = bloc.stream.firstWhere(
      (state) =>
          state.selectedPerson?.detailLoaded == true &&
          state.organization?.manager != null,
    );
    bloc.add(ContactsPersonSelected(bloc.state.people.first));
    final state = await detailed;

    expect(state.selectedPerson?.title, 'Системный аналитик');
    expect(
      state.organization?.manager?.displayName,
      'Алейникова Валерия Юрьевна',
    );
    expect(state.selectedPerson?.notes, isNotEmpty);
  });
}

class _FakeContactsApi extends EwsApi {
  int findCalls = 0;

  static const _directory = ContactDirectory(
    id: 'folder-contacts',
    name: 'Контакты',
    kind: ContactDirectoryKind.folder,
    group: ContactDirectoryGroup.personal,
  );

  static const _person = Contact(
    id: 'persona-1',
    displayName: 'Самсонов Максим Владимирович',
    emails: ['SamsonovMV1@it.mos.ru'],
    phones: [],
    company: 'ГКУ Инфогород',
  );

  @override
  Future<List<ContactDirectory>> fetchContactDirectories() async {
    return const [_directory];
  }

  @override
  Future<ContactFindResult> findPeople({
    required ContactDirectory directory,
    String query = '',
    int offset = 0,
    int limit = 50,
  }) async {
    findCalls += 1;
    return const ContactFindResult(people: [_person], total: 1, offset: 0);
  }

  @override
  Future<Contact> fetchPersona(String personaId) async {
    return _person.copyWith(
      title: 'Системный аналитик',
      department: 'Отдел управления разработкой цифрового двойника',
      detailLoaded: true,
    );
  }

  @override
  Future<List<String>> fetchPersonaNotes(String personaId) async {
    return const ['Карточка из GAL'];
  }

  @override
  Future<ContactOrganization> fetchOrganizationHierarchy({
    required String email,
    String? galObjectGuid,
  }) async {
    return const ContactOrganization(
      manager: ContactOrgPerson(
        id: 'mgr',
        displayName: 'Алейникова Валерия Юрьевна',
        title: 'Руководитель проектов',
      ),
    );
  }
}
