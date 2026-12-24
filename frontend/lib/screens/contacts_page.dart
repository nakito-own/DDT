import 'package:bolt_ui_kit/bolt_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:url_launcher/url_launcher.dart';

import '../blocs/contacts/contacts_bloc.dart';
import '../models/contact.dart';
import '../theme/ddt_icons.dart';
import '../theme/ddt_theme.dart';
import '../theme/ddt_typography.dart';
import '../utils/ddt_toast.dart';
import '../utils/mail_compose.dart';
import '../widgets/contact_persona_avatar.dart';
import '../widgets/contacts_skeleton.dart';
import '../widgets/ddt_adaptive.dart';
import '../widgets/ddt_app_input.dart';
import '../widgets/ddt_icon.dart';
import '../widgets/ddt_panel_primary_button.dart';
import '../widgets/ddt_scroll_edge_fade.dart';
import '../widgets/ddt_section_sidebar.dart';
import '../widgets/ddt_shell_metrics.dart';
import '../widgets/ddt_tappable.dart';
import 'mail_compose_page.dart';

class ContactsPage extends StatefulWidget {
  const ContactsPage({super.key});

  @override
  State<ContactsPage> createState() => _ContactsPageState();
}

class _ContactsPageState extends State<ContactsPage> {
  late final ContactsBloc _bloc;

  @override
  void initState() {
    super.initState();
    _bloc = ContactsBloc()..add(const ContactsLoadRequested());
  }

  @override
  void dispose() {
    _bloc.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(value: _bloc, child: const _ContactsView());
  }
}

class _ContactsView extends StatelessWidget {
  const _ContactsView();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ContactsBloc, ContactsState>(
      buildWhen: (previous, current) =>
          previous.isLoading != current.isLoading ||
          previous.errorMessage != current.errorMessage ||
          previous.directories.isEmpty != current.directories.isEmpty,
      builder: (context, state) {
        if (state.isLoading && state.directories.isEmpty) {
          return const ContactsPageSkeleton();
        }
        if (state.errorMessage != null && state.directories.isEmpty) {
          return _ErrorState(
            message: state.errorMessage!,
            onRetry: () =>
                context.read<ContactsBloc>().add(const ContactsLoadRequested()),
          );
        }
        return DdtAdaptiveSectionColumns(
          sheetTitle: 'Каталоги',
          sheetIcon: DdtIcons.contacts,
          sidebar: const _ContactsSidebar(),
          body: const _ContactsBody(),
        );
      },
    );
  }
}

class _ContactsSidebar extends StatelessWidget {
  const _ContactsSidebar();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ContactsBloc, ContactsState>(
      builder: (context, state) {
        return DdtSectionSidebarPane(
          extraTopFade: 36.h,
          listTopGap: 6.h,
          pinned: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DdtSectionSidebarField(
                gapAbove: false,
                child: DdtPanelPrimaryButton(
                  label: 'Добавить контакт',
                  icon: DdtIcons.add,
                  onPressed: () {},
                ),
              ),
              SizedBox(height: DdtSectionSidebar.afterPrimaryButtonGap),
              const DdtSectionSidebarTitle(title: 'Контакты'),
              SizedBox(height: DdtSectionSidebar.afterTitleGap),
              const DdtSectionSidebarField(
                label: 'Поиск',
                gapAbove: false,
                child: _ContactsSearchField(),
              ),
            ],
          ),
          children: [
            _DirectoryGroup(
              title: 'Мои контакты',
              directories: state.directoriesIn(ContactDirectoryGroup.personal),
              selected: state.selectedDirectory,
            ),
            _DirectoryGroup(
              title: 'Списки',
              directories: state.directoriesIn(ContactDirectoryGroup.lists),
              selected: state.selectedDirectory,
            ),
            _DirectoryGroup(
              title: 'Каталог',
              directories: state.directoriesIn(ContactDirectoryGroup.catalog),
              selected: state.selectedDirectory,
            ),
            _DirectoryGroup(
              title: 'Организации',
              directories: state.directoriesIn(
                ContactDirectoryGroup.organization,
              ),
              selected: state.selectedDirectory,
            ),
          ],
        );
      },
    );
  }
}

class _ContactsSearchField extends StatefulWidget {
  const _ContactsSearchField();

  @override
  State<_ContactsSearchField> createState() => _ContactsSearchFieldState();
}

class _ContactsSearchFieldState extends State<_ContactsSearchField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: context.read<ContactsBloc>().state.searchQuery,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DdtAppInput(
      hint: 'Имя, почта или организация',
      controller: _controller,
      type: InputType.search,
      variant: DdtInputVariant.compact,
      prefixIcon: DdtIcons.search,
      onChanged: (value) =>
          context.read<ContactsBloc>().add(ContactsSearchQueryChanged(value)),
    );
  }
}

class _DirectoryGroup extends StatelessWidget {
  const _DirectoryGroup({
    required this.title,
    required this.directories,
    required this.selected,
  });

  final String title;
  final List<ContactDirectory> directories;
  final ContactDirectory? selected;

  @override
  Widget build(BuildContext context) {
    if (directories.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(bottom: 12.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(8.w, 4.h, 8.w, 6.h),
            child: Text(
              title,
              style: DdtTheme.style(
                fontSize: DdtTypography.labelSmallSize,
                fontWeight: FontWeight.w600,
                color: DdtTheme.textMuted(context),
              ),
            ),
          ),
          for (final directory in directories)
            _DirectoryTile(
              directory: directory,
              selected: selected?.key == directory.key,
            ),
        ],
      ),
    );
  }
}

class _DirectoryTile extends StatelessWidget {
  const _DirectoryTile({required this.directory, required this.selected});

  final ContactDirectory directory;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return DdtTappable(
      onTap: () => context.read<ContactsBloc>().add(
        ContactsDirectorySelected(directory),
      ),
      selected: selected,
      enableHoverFill: true,
      borderRadius: BorderRadius.circular(8.r),
      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 8.h),
      child: Row(
        children: [
          DdtIcon(
            directory.group == ContactDirectoryGroup.organization
                ? DdtIcons.briefcase
                : directory.kind == ContactDirectoryKind.addressList
                ? DdtIcons.globe
                : DdtIcons.folder,
            size: 14.sp,
            color: selected
                ? DdtTheme.primaryColor
                : DdtTheme.textSecondary(context),
          ),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(
              directory.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: DdtTheme.style(
                fontSize: DdtTypography.labelSize,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: DdtTheme.taskCardTextPrimary(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactsBody extends StatelessWidget {
  const _ContactsBody();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ContactsBloc, ContactsState>(
      builder: (context, state) {
        if (DdtAdaptive.isCompact(context) && state.selectedPerson != null) {
          return _ContactDetailPane(
            onBack: () =>
                context.read<ContactsBloc>().add(const ContactsPersonCleared()),
          );
        }

        final list = _ContactsList(state: state);
        if (DdtAdaptive.isCompact(context)) return list;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 8, child: list),
            SizedBox(width: 8.w),
            const Expanded(flex: 9, child: _ContactDetailPane()),
          ],
        );
      },
    );
  }
}

class _ContactsList extends StatefulWidget {
  const _ContactsList({required this.state});

  final ContactsState state;

  @override
  State<_ContactsList> createState() => _ContactsListState();
}

class _ContactsListState extends State<_ContactsList> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.pixels < _scroll.position.maxScrollExtent - 240) {
      return;
    }
    context.read<ContactsBloc>().add(const ContactsLoadMoreRequested());
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final metrics = DdtShellMetrics.maybeOf(context);
    final top = metrics?.contentInsetTop ?? 0;
    final bottom = DdtScrollEdgeFade.listBottomPadding(context);

    if (state.isLoading && state.people.isEmpty) {
      return const ContactsListSkeleton();
    }
    if (state.errorMessage != null && state.people.isEmpty) {
      return _ErrorState(
        message: state.errorMessage!,
        onRetry: () => context.read<ContactsBloc>().add(
          const ContactsPeopleReloadRequested(),
        ),
      );
    }

    final titleHeight = DdtTypography.sectionTitleSize + 8.h;
    final headerExtent = top + titleHeight + 16.h;
    final topFade = headerExtent + DdtScrollEdgeFade.fadeHeight(context);
    final bottomFade = DdtScrollEdgeFade.fadeHeight(context);

    return Stack(
      fit: StackFit.expand,
      children: [
        DdtContentFadeMask(
          topFade: topFade,
          bottomFade: bottomFade,
          child: state.people.isEmpty
              ? ListView(
                  padding: EdgeInsets.only(top: headerExtent, bottom: bottom),
                  children: [
                    SizedBox(height: 80.h),
                    Center(
                      child: Text(
                        state.searchQuery.trim().isEmpty
                            ? 'В этом каталоге нет контактов'
                            : 'Никого не найдено',
                        style: DdtTheme.style(
                          fontSize: DdtTypography.bodyLargeSize,
                        ),
                      ),
                    ),
                  ],
                )
              : ListView.separated(
                  controller: _scroll,
                  padding: EdgeInsets.only(top: headerExtent, bottom: bottom),
                  itemCount:
                      state.people.length + (state.isLoadingMore ? 1 : 0),
                  separatorBuilder: (_, _) => SizedBox(height: 8.h),
                  itemBuilder: (context, index) {
                    if (index >= state.people.length) {
                      return const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final person = state.people[index];
                    return _ContactListTile(
                      contact: person,
                      selected: state.selectedPerson?.id == person.id,
                    );
                  },
                ),
        ),
        Positioned(
          top: top,
          left: 4.w,
          right: 4.w,
          child: Text(
            _listTitle(state),
            style: DdtTheme.style(
              fontSize: DdtTypography.sectionTitleSize,
              fontWeight: FontWeight.w600,
              color: DdtTheme.taskCardTextPrimary(context),
            ),
          ),
        ),
      ],
    );
  }

  String _listTitle(ContactsState state) {
    final name = state.selectedDirectory?.name ?? 'Контакты';
    if (state.searchQuery.trim().isNotEmpty) {
      return 'Поиск · ${state.people.length}';
    }
    if (state.total > 0) return '$name · ${state.total}';
    return name;
  }
}

class _ContactListTile extends StatelessWidget {
  const _ContactListTile({required this.contact, required this.selected});

  final Contact contact;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return DdtTheme.taskCardGlass(
      context: context,
      padding: EdgeInsets.all(12.w),
      onTap: () =>
          context.read<ContactsBloc>().add(ContactsPersonSelected(contact)),
      child: Row(
        children: [
          ContactPersonaAvatar(
            contact: contact,
            size: 40.w,
            borderRadius: BorderRadius.circular(10.r),
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  contact.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DdtTheme.style(
                    fontSize: DdtTypography.bodyLargeSize,
                    fontWeight: FontWeight.w600,
                    color: selected
                        ? DdtTheme.primaryColor
                        : DdtTheme.taskCardTextPrimary(context),
                  ),
                ),
                if (contact.subtitle.isNotEmpty) ...[
                  SizedBox(height: 2.h),
                  Text(
                    contact.subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: DdtTheme.style(
                      fontSize: DdtTypography.labelSize,
                      color: DdtTheme.textSecondary(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactDetailPane extends StatelessWidget {
  const _ContactDetailPane({this.onBack});

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ContactsBloc, ContactsState>(
      builder: (context, state) {
        final person = state.selectedPerson;
        if (person == null) {
          return Padding(
            padding: DdtShellMetrics.fixedTopPadding(context),
            child: Center(
              child: Text(
                'Выберите контакт, чтобы открыть карточку',
                style: DdtTheme.style(
                  fontSize: DdtTypography.bodyLargeSize,
                  color: DdtTheme.textSecondary(context),
                ),
              ),
            ),
          );
        }

        final top = DdtShellMetrics.maybeOf(context)?.contentInsetTop ?? 0;
        final bottom = DdtScrollEdgeFade.listBottomPadding(context);
        final showSkeleton = state.isLoadingDetail && !person.detailLoaded;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (onBack != null)
              Padding(
                padding: EdgeInsets.only(top: top),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: DdtTappable(
                    onTap: onBack,
                    padding: EdgeInsets.fromLTRB(4.w, 8.h, 4.w, 0),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DdtIcon(DdtIcons.back, size: 16.sp),
                        SizedBox(width: 6.w),
                        Text(
                          'К списку',
                          style: DdtTheme.style(
                            fontSize: DdtTypography.labelSize,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Expanded(
              child: showSkeleton
                  ? ContactsDetailSkeleton(includeTopInset: onBack == null)
                  : ListView(
                      padding: EdgeInsets.fromLTRB(
                        4.w,
                        onBack == null ? top : 12.h,
                        4.w,
                        bottom,
                      ),
                      children: [
                        _DetailHeader(person: person),
                        if (state.detailErrorMessage != null) ...[
                          SizedBox(height: 12.h),
                          Text(
                            state.detailErrorMessage!,
                            style: DdtTheme.style(
                              fontSize: DdtTypography.labelSize,
                              color: DdtTheme.textSecondary(context),
                            ),
                          ),
                        ],
                        SizedBox(height: 16.h),
                        _DetailActions(person: person),
                        SizedBox(height: 16.h),
                        _DetailFields(person: person),
                        if (person.notes.isNotEmpty) ...[
                          SizedBox(height: 16.h),
                          _NotesBlock(notes: person.notes),
                        ],
                        if (state.organization != null &&
                            !state.organization!.isEmpty) ...[
                          SizedBox(height: 16.h),
                          _OrganizationBlock(organization: state.organization!),
                        ],
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _DetailHeader extends StatelessWidget {
  const _DetailHeader({required this.person});

  final Contact person;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ContactPersonaAvatar(
          contact: person,
          size: 94.w,
          borderRadius: BorderRadius.circular(18.r),
        ),
        SizedBox(width: 14.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                person.displayName,
                style: DdtTheme.style(
                  fontSize: DdtTypography.sectionTitleSize,
                  fontWeight: FontWeight.w700,
                  color: DdtTheme.taskCardTextPrimary(context),
                ),
              ),
              SizedBox(height: 4.h),
              Text(
                person.typeLabel,
                style: DdtTheme.style(
                  fontSize: DdtTypography.labelSize,
                  color: DdtTheme.textMuted(context),
                ),
              ),
              if ((person.title ?? '').isNotEmpty) ...[
                SizedBox(height: 6.h),
                Text(
                  person.title!,
                  style: DdtTheme.style(
                    fontSize: DdtTypography.bodySize,
                    color: DdtTheme.textSecondary(context),
                  ),
                ),
              ],
              if ((person.department ?? '').isNotEmpty)
                Text(
                  person.department!,
                  style: DdtTheme.style(
                    fontSize: DdtTypography.labelSize,
                    color: DdtTheme.textSecondary(context),
                  ),
                ),
              if ((person.company ?? '').isNotEmpty)
                Text(
                  person.company!,
                  style: DdtTheme.style(
                    fontSize: DdtTypography.labelSize,
                    color: DdtTheme.textSecondary(context),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DetailActions extends StatelessWidget {
  const _DetailActions({required this.person});

  final Contact person;

  @override
  Widget build(BuildContext context) {
    final email = person.primaryEmail;
    if (email == null) return const SizedBox.shrink();
    return Row(
      children: [
        Expanded(
          child: _ContactActionButton(
            label: 'Написать',
            icon: DdtIcons.mail,
            primary: true,
            onPressed: () =>
                _composeToContact(context, person: person, email: email),
          ),
        ),
        SizedBox(width: 8.w),
        Expanded(
          child: _ContactActionButton(
            label: 'Копировать почту',
            icon: DdtIcons.copy,
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: email));
              if (!context.mounted) return;
              DdtToast.show(
                message: 'Адрес скопирован',
                type: ToastType.success,
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ContactActionButton extends StatefulWidget {
  const _ContactActionButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.primary = false,
    this.expand = true,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool primary;
  final bool expand;

  @override
  State<_ContactActionButton> createState() => _ContactActionButtonState();
}

class _ContactActionButtonState extends State<_ContactActionButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color fill;
    final Color foreground;
    final BorderSide side;
    if (widget.primary) {
      fill = _pressed
          ? const Color(0xFF3730A3)
          : _hovered
          ? DdtTheme.primaryHoverColor
          : DdtTheme.primaryColor;
      foreground = Colors.white;
      side = BorderSide(
        color: Colors.white.withValues(alpha: isDark ? 0.20 : 0.24),
        width: DdtTheme.borderWidth,
      );
    } else {
      final hoverFill = DdtTheme.surfaceSubtle(context);
      fill = _hovered || _pressed ? hoverFill : hoverFill.withValues(alpha: 0);
      foreground = DdtTheme.textPrimary(context);
      side = BorderSide(
        color: DdtTheme.borderStrong(context),
        width: DdtTheme.borderWidth,
      );
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: DdtTheme.selectionAnimationDuration,
          curve: DdtTheme.selectionAnimationCurve,
          width: widget.expand ? double.infinity : null,
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: DdtTheme.inputControlBorderRadius,
            border: Border.fromBorderSide(side),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              DdtIcon(widget.icon, size: 15, color: foreground),
              const SizedBox(width: 7),
              Text(
                widget.label,
                style: DdtTheme.style(
                  fontSize: DdtTypography.bodySize,
                  fontWeight: FontWeight.w600,
                  color: foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void _composeToContact(
  BuildContext context, {
  required Contact person,
  required String email,
}) {
  openMailComposePage(
    context,
    draft: MailComposeDraft.toRecipient(
      email: email,
      displayName: person.displayName,
    ),
  );
}

class _DetailFields extends StatelessWidget {
  const _DetailFields({required this.person});

  final Contact person;

  @override
  Widget build(BuildContext context) {
    final fields = <_InfoRow>[
      for (final email in person.emails)
        _InfoRow(
          icon: DdtIcons.mail,
          label: 'Почта',
          value: email,
          onTap: () => _composeToContact(context, person: person, email: email),
        ),
      for (final phone in person.phones)
        _InfoRow(
          icon: DdtIcons.phone,
          label: 'Телефон',
          value: phone,
          onTap: () => launchUrl(Uri.parse('tel:$phone')),
        ),
      if ((person.office ?? '').isNotEmpty)
        _InfoRow(
          icon: DdtIcons.location,
          label: 'Кабинет',
          value: person.office!,
        ),
      for (final address in person.addresses)
        if (!address.isEmpty)
          _InfoRow(
            icon: DdtIcons.location,
            label: 'Адрес',
            value: address.formatted,
          ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: fields,
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: DdtTappable(
        onTap: onTap,
        enableHoverFill: onTap != null,
        borderRadius: BorderRadius.circular(10.r),
        backgroundColor: DdtTheme.surfaceSubtle(context),
        padding: EdgeInsets.fromLTRB(12.w, 10.h, 12.w, 10.h),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            DdtIcon(icon, size: 16.sp, color: DdtTheme.textSecondary(context)),
            SizedBox(width: 10.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: DdtTheme.style(
                      fontSize: DdtTypography.labelSmallSize,
                      color: DdtTheme.textMuted(context),
                    ),
                  ),
                  Text(
                    value,
                    style: DdtTheme.style(
                      fontSize: DdtTypography.bodySize,
                      color: DdtTheme.taskCardTextPrimary(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotesBlock extends StatelessWidget {
  const _NotesBlock({required this.notes});

  final List<String> notes;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Заметки',
          style: DdtTheme.style(
            fontSize: DdtTypography.sectionTitleSize,
            fontWeight: FontWeight.w600,
          ),
        ),
        SizedBox(height: 8.h),
        for (final note in notes)
          Padding(
            padding: EdgeInsets.only(bottom: 8.h),
            child: Text(
              note,
              style: DdtTheme.style(
                fontSize: DdtTypography.bodySize,
                color: DdtTheme.textSecondary(context),
              ),
            ),
          ),
      ],
    );
  }
}

class _OrganizationBlock extends StatelessWidget {
  const _OrganizationBlock({required this.organization});

  final ContactOrganization organization;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Структура',
          style: DdtTheme.style(
            fontSize: DdtTypography.sectionTitleSize,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (organization.manager != null) ...[
          SizedBox(height: 10.h),
          _OrgSection(title: 'Руководитель', people: [organization.manager!]),
        ],
        if (organization.managementChain.isNotEmpty)
          _OrgSection(
            title: 'Цепочка руководства',
            people: organization.managementChain,
          ),
        if (organization.peers.isNotEmpty)
          _OrgSection(title: 'Коллеги', people: organization.peers),
        if (organization.directReports.isNotEmpty)
          _OrgSection(title: 'Подчинённые', people: organization.directReports),
      ],
    );
  }
}

class _OrgSection extends StatefulWidget {
  const _OrgSection({required this.title, required this.people});

  final String title;
  final List<ContactOrgPerson> people;

  @override
  State<_OrgSection> createState() => _OrgSectionState();
}

class _OrgSectionState extends State<_OrgSection> {
  static const _previewCount = 8;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final people = widget.people;
    final visible = _expanded || people.length <= _previewCount
        ? people
        : people.take(_previewCount).toList();
    final hidden = people.length - visible.length;

    return Padding(
      padding: EdgeInsets.only(top: 10.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.title,
            style: DdtTheme.style(
              fontSize: DdtTypography.labelSize,
              fontWeight: FontWeight.w600,
              color: DdtTheme.textMuted(context),
            ),
          ),
          SizedBox(height: 8.h),
          SizedBox(
            height: 10.h,
            width: 22.w,
            child: CustomPaint(
              painter: _OrgStemPainter(
                color: DdtTheme.borderStrong(context),
                strokeWidth: 1.4,
              ),
            ),
          ),
          for (var index = 0; index < visible.length; index++)
            _OrgBranch(
              isLast: index == visible.length - 1 && hidden == 0,
              child: DdtTappable(
                onTap: () => context.read<ContactsBloc>().add(
                  ContactsOrgPersonSelected(visible[index]),
                ),
                enableHoverFill: true,
                borderRadius: BorderRadius.circular(8.r),
                padding: EdgeInsets.symmetric(vertical: 6.h, horizontal: 4.w),
                child: Row(
                  children: [
                    ContactPersonaAvatar(
                      contact: Contact(
                        id: visible[index].id,
                        displayName: visible[index].displayName,
                        emails: [
                          if ((visible[index].email ?? '').isNotEmpty)
                            visible[index].email!,
                        ],
                        phones: const [],
                        adObjectId: visible[index].adObjectId,
                      ),
                      size: 32.w,
                      borderRadius: BorderRadius.circular(8.r),
                    ),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            visible[index].displayName,
                            style: DdtTheme.style(
                              fontSize: DdtTypography.bodySize,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if ((visible[index].title ?? '').isNotEmpty)
                            Text(
                              visible[index].title!,
                              style: DdtTheme.style(
                                fontSize: DdtTypography.labelSize,
                                color: DdtTheme.textSecondary(context),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (hidden > 0)
            _OrgBranch(
              isLast: true,
              child: DdtTappable(
                onTap: () => setState(() => _expanded = true),
                enableHoverFill: true,
                borderRadius: BorderRadius.circular(8.r),
                padding: EdgeInsets.symmetric(vertical: 8.h, horizontal: 4.w),
                child: Text(
                  'Показать ещё $hidden',
                  style: DdtTheme.style(
                    fontSize: DdtTypography.labelSize,
                    fontWeight: FontWeight.w600,
                    color: DdtTheme.primaryColor,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _OrgBranch extends StatelessWidget {
  const _OrgBranch({required this.isLast, required this.child});

  final bool isLast;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final gutter = 22.w;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: gutter,
            child: CustomPaint(
              painter: _OrgBranchPainter(
                color: DdtTheme.borderStrong(context),
                isLast: isLast,
                radius: 8.r,
                strokeWidth: 1.4,
              ),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _OrgStemPainter extends CustomPainter {
  const _OrgStemPainter({required this.color, required this.strokeWidth});

  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(8, 0), Offset(8, size.height), paint);
  }

  @override
  bool shouldRepaint(covariant _OrgStemPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
  }
}

class _OrgBranchPainter extends CustomPainter {
  const _OrgBranchPainter({
    required this.color,
    required this.isLast,
    required this.radius,
    required this.strokeWidth,
  });

  final Color color;
  final bool isLast;
  final double radius;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final x = 8.0;
    final midY = size.height / 2;
    final corner = radius.clamp(4.0, midY);
    final path = Path()..moveTo(x, 0);
    if (isLast) {
      path
        ..lineTo(x, midY - corner)
        ..arcToPoint(
          Offset(x + corner, midY),
          radius: Radius.circular(corner),
          clockwise: false,
        )
        ..lineTo(size.width, midY);
    } else {
      path.lineTo(x, size.height);
      canvas.drawPath(path, paint);
      final elbow = Path()
        ..moveTo(x, midY - corner)
        ..arcToPoint(
          Offset(x + corner, midY),
          radius: Radius.circular(corner),
          clockwise: false,
        )
        ..lineTo(size.width, midY);
      canvas.drawPath(elbow, paint);
      return;
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _OrgBranchPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.isLast != isLast ||
        oldDelegate.radius != radius ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(24.w),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: DdtTheme.style(fontSize: DdtTypography.bodyLargeSize),
            ),
            SizedBox(height: 12.h),
            _ContactActionButton(
              label: 'Повторить',
              icon: DdtIcons.refresh,
              primary: true,
              expand: false,
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }
}
