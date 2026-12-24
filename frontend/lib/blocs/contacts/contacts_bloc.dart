import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../models/contact.dart';
import '../../services/ews_api.dart';

part 'contacts_event.dart';
part 'contacts_state.dart';

class ContactsBloc extends Bloc<ContactsEvent, ContactsState> {
  ContactsBloc({EwsApi? api})
    : _api = api ?? ewsApi,
      super(const ContactsState()) {
    on<ContactsLoadRequested>(_onLoadRequested);
    on<ContactsSearchQueryChanged>(_onSearchQueryChanged);
    on<ContactsPeopleReloadRequested>(_onPeopleReloadRequested);
    on<ContactsDirectorySelected>(_onDirectorySelected);
    on<ContactsLoadMoreRequested>(_onLoadMoreRequested);
    on<ContactsPersonSelected>(_onPersonSelected);
    on<ContactsPersonCleared>(_onPersonCleared);
    on<ContactsOrgPersonSelected>(_onOrgPersonSelected);
  }

  static const _pageSize = 50;

  final EwsApi _api;
  Timer? _searchDebounce;
  int _listGeneration = 0;
  int _detailGeneration = 0;

  Future<void> _onLoadRequested(
    ContactsLoadRequested event,
    Emitter<ContactsState> emit,
  ) async {
    emit(state.copyWith(isLoading: true, errorMessage: () => null));

    try {
      final directories = await _api.fetchContactDirectories();
      final selected =
          _preferredDirectory(directories, state.selectedDirectory) ??
          (directories.isEmpty ? null : directories.first);
      emit(
        state.copyWith(
          directories: directories,
          selectedDirectory: () => selected,
        ),
      );
      if (selected == null) {
        emit(
          state.copyWith(
            isLoading: false,
            people: const [],
            total: 0,
            hasMore: false,
          ),
        );
        return;
      }
      await _loadPeople(emit, directory: selected, reset: true);
    } catch (error) {
      emit(
        state.copyWith(isLoading: false, errorMessage: () => _message(error)),
      );
    }
  }

  void _onSearchQueryChanged(
    ContactsSearchQueryChanged event,
    Emitter<ContactsState> emit,
  ) {
    emit(state.copyWith(searchQuery: event.query));
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      add(const ContactsPeopleReloadRequested());
    });
  }

  Future<void> _onPeopleReloadRequested(
    ContactsPeopleReloadRequested event,
    Emitter<ContactsState> emit,
  ) async {
    final directory = state.selectedDirectory;
    if (directory == null) {
      add(const ContactsLoadRequested());
      return;
    }
    emit(
      state.copyWith(
        isLoading: true,
        errorMessage: () => null,
        selectedPerson: () => null,
        organization: () => null,
      ),
    );
    await _loadPeople(emit, directory: directory, reset: true);
  }

  Future<void> _onDirectorySelected(
    ContactsDirectorySelected event,
    Emitter<ContactsState> emit,
  ) async {
    emit(
      state.copyWith(
        selectedDirectory: () => event.directory,
        selectedPerson: () => null,
        organization: () => null,
        people: const [],
        total: 0,
        hasMore: false,
        isLoading: true,
        errorMessage: () => null,
      ),
    );
    await _loadPeople(emit, directory: event.directory, reset: true);
  }

  Future<void> _onLoadMoreRequested(
    ContactsLoadMoreRequested event,
    Emitter<ContactsState> emit,
  ) async {
    final directory = state.selectedDirectory;
    if (directory == null ||
        state.isLoading ||
        state.isLoadingMore ||
        !state.hasMore) {
      return;
    }
    emit(state.copyWith(isLoadingMore: true));
    await _loadPeople(emit, directory: directory, reset: false);
  }

  Future<void> _onPersonSelected(
    ContactsPersonSelected event,
    Emitter<ContactsState> emit,
  ) async {
    emit(
      state.copyWith(
        selectedPerson: () => event.person,
        organization: () => null,
        isLoadingDetail: true,
        detailErrorMessage: () => null,
      ),
    );
    await _loadDetail(emit, event.person);
  }

  void _onPersonCleared(
    ContactsPersonCleared event,
    Emitter<ContactsState> emit,
  ) {
    emit(
      state.copyWith(
        selectedPerson: () => null,
        organization: () => null,
        isLoadingDetail: false,
        detailErrorMessage: () => null,
      ),
    );
  }

  Future<void> _onOrgPersonSelected(
    ContactsOrgPersonSelected event,
    Emitter<ContactsState> emit,
  ) async {
    final org = event.person;
    Contact? match;
    for (final person in state.people) {
      if (person.id == org.id) {
        match = person;
        break;
      }
    }
    final stub =
        match ??
        Contact(
          id: org.id,
          displayName: org.displayName,
          emails: [if ((org.email ?? '').isNotEmpty) org.email!],
          phones: const [],
          title: org.title,
          adObjectId: org.adObjectId,
        );
    add(ContactsPersonSelected(stub));
  }

  Future<void> _loadPeople(
    Emitter<ContactsState> emit, {
    required ContactDirectory directory,
    required bool reset,
  }) async {
    final generation = ++_listGeneration;
    try {
      final result = await _api.findPeople(
        directory: directory,
        query: state.searchQuery,
        offset: reset ? 0 : state.people.length,
        limit: _pageSize,
      );
      if (generation != _listGeneration) return;
      final people = reset
          ? result.people
          : [...state.people, ...result.people];
      emit(
        state.copyWith(
          isLoading: false,
          isLoadingMore: false,
          people: people,
          total: result.total > 0 ? result.total : people.length,
          hasMore:
              result.people.length >= _pageSize &&
              (result.total <= 0 || people.length < result.total),
          errorMessage: () => null,
        ),
      );
    } catch (error) {
      if (generation != _listGeneration) return;
      emit(
        state.copyWith(
          isLoading: false,
          isLoadingMore: false,
          errorMessage: () => _message(error),
        ),
      );
    }
  }

  Future<void> _loadDetail(Emitter<ContactsState> emit, Contact person) async {
    final generation = ++_detailGeneration;
    try {
      var detail = person;
      if (person.id.isNotEmpty) {
        detail = await _api.fetchPersona(person.id);
      }
      if (generation != _detailGeneration) return;

      var notes = detail.notes;
      try {
        notes = await _api.fetchPersonaNotes(person.id);
      } catch (_) {}
      if (generation != _detailGeneration) return;

      ContactOrganization? organization;
      final email = detail.primaryEmail;
      if (email != null && email.isNotEmpty) {
        try {
          organization = await _api.fetchOrganizationHierarchy(
            email: email,
            galObjectGuid: detail.adObjectId,
          );
        } catch (_) {
          organization = const ContactOrganization();
        }
      }
      if (generation != _detailGeneration) return;

      emit(
        state.copyWith(
          selectedPerson: () => detail.copyWith(notes: notes),
          organization: () => organization,
          isLoadingDetail: false,
          detailErrorMessage: () => null,
        ),
      );
    } catch (error) {
      if (generation != _detailGeneration) return;
      emit(
        state.copyWith(
          isLoadingDetail: false,
          detailErrorMessage: () => _message(error),
        ),
      );
    }
  }

  ContactDirectory? _preferredDirectory(
    List<ContactDirectory> directories,
    ContactDirectory? current,
  ) {
    if (current != null) {
      for (final directory in directories) {
        if (directory.key == current.key) return directory;
      }
    }
    for (final directory in directories) {
      if (directory.group == ContactDirectoryGroup.personal &&
          directory.name == 'Контакты') {
        return directory;
      }
    }
    for (final directory in directories) {
      if (directory.name == 'All Users') return directory;
    }
    return directories.isEmpty ? null : directories.first;
  }

  String _message(Object error) {
    return error.toString().replaceFirst('Exception: ', '');
  }

  @override
  Future<void> close() {
    _searchDebounce?.cancel();
    return super.close();
  }
}
