part of 'contacts_bloc.dart';

sealed class ContactsEvent extends Equatable {
  const ContactsEvent();

  @override
  List<Object?> get props => [];
}

final class ContactsLoadRequested extends ContactsEvent {
  const ContactsLoadRequested();
}

final class ContactsSearchQueryChanged extends ContactsEvent {
  const ContactsSearchQueryChanged(this.query);

  final String query;

  @override
  List<Object?> get props => [query];
}

final class ContactsPeopleReloadRequested extends ContactsEvent {
  const ContactsPeopleReloadRequested();
}

final class ContactsDirectorySelected extends ContactsEvent {
  const ContactsDirectorySelected(this.directory);

  final ContactDirectory directory;

  @override
  List<Object?> get props => [directory.key];
}

final class ContactsLoadMoreRequested extends ContactsEvent {
  const ContactsLoadMoreRequested();
}

final class ContactsPersonSelected extends ContactsEvent {
  const ContactsPersonSelected(this.person);

  final Contact person;

  @override
  List<Object?> get props => [person.id];
}

final class ContactsPersonCleared extends ContactsEvent {
  const ContactsPersonCleared();
}

final class ContactsOrgPersonSelected extends ContactsEvent {
  const ContactsOrgPersonSelected(this.person);

  final ContactOrgPerson person;

  @override
  List<Object?> get props => [person.id, person.email];
}
