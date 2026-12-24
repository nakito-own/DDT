part of 'contacts_bloc.dart';

final class ContactsState extends Equatable {
  const ContactsState({
    this.directories = const [],
    this.selectedDirectory,
    this.people = const [],
    this.selectedPerson,
    this.organization,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.isLoadingDetail = false,
    this.hasMore = false,
    this.total = 0,
    this.errorMessage,
    this.detailErrorMessage,
    this.searchQuery = '',
  });

  final List<ContactDirectory> directories;
  final ContactDirectory? selectedDirectory;
  final List<Contact> people;
  final Contact? selectedPerson;
  final ContactOrganization? organization;
  final bool isLoading;
  final bool isLoadingMore;
  final bool isLoadingDetail;
  final bool hasMore;
  final int total;
  final String? errorMessage;
  final String? detailErrorMessage;
  final String searchQuery;

  List<ContactDirectory> directoriesIn(ContactDirectoryGroup group) {
    return [
      for (final directory in directories)
        if (directory.group == group) directory,
    ];
  }

  ContactsState copyWith({
    List<ContactDirectory>? directories,
    ContactDirectory? Function()? selectedDirectory,
    List<Contact>? people,
    Contact? Function()? selectedPerson,
    ContactOrganization? Function()? organization,
    bool? isLoading,
    bool? isLoadingMore,
    bool? isLoadingDetail,
    bool? hasMore,
    int? total,
    String? Function()? errorMessage,
    String? Function()? detailErrorMessage,
    String? searchQuery,
  }) {
    return ContactsState(
      directories: directories ?? this.directories,
      selectedDirectory: selectedDirectory != null
          ? selectedDirectory()
          : this.selectedDirectory,
      people: people ?? this.people,
      selectedPerson: selectedPerson != null
          ? selectedPerson()
          : this.selectedPerson,
      organization: organization != null ? organization() : this.organization,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isLoadingDetail: isLoadingDetail ?? this.isLoadingDetail,
      hasMore: hasMore ?? this.hasMore,
      total: total ?? this.total,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      detailErrorMessage: detailErrorMessage != null
          ? detailErrorMessage()
          : this.detailErrorMessage,
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }

  @override
  List<Object?> get props => [
    directories,
    selectedDirectory,
    people,
    selectedPerson,
    organization,
    isLoading,
    isLoadingMore,
    isLoadingDetail,
    hasMore,
    total,
    errorMessage,
    detailErrorMessage,
    searchQuery,
  ];
}
