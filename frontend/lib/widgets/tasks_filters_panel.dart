import 'package:bolt_ui_kit/bolt_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../theme/ddt_icons.dart';

import '../blocs/tasks/tasks_bloc.dart';
import '../models/queue_settings.dart';
import '../models/task_priority.dart';
import '../models/task_status.dart';
import '../models/user_profile.dart';
import '../services/directory_users.dart';
import '../theme/ddt_theme.dart';
import '../utils/task_formatters.dart';
import 'analytics_period_calendar.dart';
import 'ddt_app_input.dart';
import '../theme/ddt_typography.dart';
import 'ddt_filter_dropdown.dart';
import 'ddt_panel_primary_button.dart';
import 'ddt_section_sidebar.dart';
import 'ddt_switch.dart';
import 'ddt_user_avatar.dart';
import 'tasks_export_panel.dart';

class TasksFiltersPanel extends StatefulWidget {
  const TasksFiltersPanel({super.key, this.onCreatePressed});

  final VoidCallback? onCreatePressed;

  @override
  State<TasksFiltersPanel> createState() => _TasksFiltersPanelState();
}

class _TasksFiltersPanelState extends State<TasksFiltersPanel> {
  late final TextEditingController _searchController;
  final Map<int, TextEditingController> _fieldControllers = {};

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: context.read<TasksBloc>().state.searchQuery,
    );
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController
      ..removeListener(_onSearchChanged)
      ..dispose();
    for (final controller in _fieldControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onSearchChanged() {
    final bloc = context.read<TasksBloc>();
    final query = _searchController.text;
    if (query == bloc.state.searchQuery) return;
    bloc.add(TasksSearchQueryChanged(query));
  }

  void _syncSearchFromBloc(String query) {
    if (_searchController.text == query) return;
    _searchController.text = query;
  }

  TaskStatus? _statusFromKey(String key) {
    for (final status in context.read<TasksBloc>().state.boardStatuses) {
      if (status.value == key) return status;
    }
    return TaskStatus.fromValue(key);
  }

  static TaskPriority? _priorityFromKey(String key) {
    if (key.isEmpty) return null;
    return TaskPriority.fromValue(key);
  }

  static TasksSortOption? _sortFromKey(String key) {
    for (final option in TasksSortOption.values) {
      if (option.name == key) return option;
    }
    return null;
  }

  String _componentSummary(TasksState state) {
    final names = [
      for (final component in state.queueComponents)
        if (component.id != null &&
            state.componentFilters.contains(component.id))
          component.name,
    ];
    if (names.isEmpty) return 'Все компоненты';
    return names.join(', ');
  }

  void _syncFieldControllers(TasksState state) {
    for (final entry in _fieldControllers.entries) {
      final text = state.fieldFilters[entry.key]?.text ?? '';
      if (entry.value.text == text) continue;
      entry.value.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  Widget _fieldFilter(
    BuildContext context,
    TasksState state,
    QueueField field,
  ) {
    final id = field.id!;
    final filter = state.fieldFilters[id] ?? const TaskFieldFilter();
    switch (field.fieldType) {
      case 'checkbox':
        final key = switch (filter.checked) {
          true => 'yes',
          false => 'no',
          null => '',
        };
        return DdtSectionSidebarField(
          label: field.name,
          child: DdtSearchableFilterDropdown(
            summary: switch (key) {
              'yes' => 'Да',
              'no' => 'Нет',
              _ => 'Все',
            },
            active: filter.checked != null,
            multi: false,
            options: const [
              DdtFilterOption(key: '', label: 'Все'),
              DdtFilterOption(key: 'yes', label: 'Да'),
              DdtFilterOption(key: 'no', label: 'Нет'),
            ],
            selected: {key},
            onSelected: (value) {
              context.read<TasksBloc>().add(
                TasksFieldFilterChanged(
                  id,
                  filter.copyWith(
                    checked: () => switch (value) {
                      'yes' => true,
                      'no' => false,
                      _ => null,
                    },
                  ),
                ),
              );
            },
          ),
        );
      case 'list':
        return DdtSectionSidebarField(
          label: field.name,
          child: DdtSearchableFilterDropdown(
            summary: filter.options.isEmpty ? 'Все' : filter.options.join(', '),
            active: filter.options.isNotEmpty,
            options: [
              for (final option in field.options)
                DdtFilterOption(key: option, label: option),
            ],
            selected: filter.options,
            emptyLabel: 'Нет вариантов',
            onSelected: (value) {
              final next = Set<String>.from(filter.options);
              if (!next.add(value)) next.remove(value);
              context.read<TasksBloc>().add(
                TasksFieldFilterChanged(id, filter.copyWith(options: next)),
              );
            },
          ),
        );
      case 'user':
        return _PersonFilterField(
          label: field.name,
          emptyLabel: 'Все',
          userId: filter.userId,
          onChanged: (userId) {
            context.read<TasksBloc>().add(
              TasksFieldFilterChanged(
                id,
                filter.copyWith(userId: () => userId),
              ),
            );
          },
        );
      default:
        final controller = _fieldControllers.putIfAbsent(id, () {
          final controller = TextEditingController(text: filter.text);
          controller.addListener(() {
            final bloc = context.read<TasksBloc>();
            final current =
                bloc.state.fieldFilters[id] ?? const TaskFieldFilter();
            if (controller.text == current.text) return;
            bloc.add(
              TasksFieldFilterChanged(
                id,
                current.copyWith(text: controller.text),
              ),
            );
          });
          return controller;
        });
        return DdtSectionSidebarField(
          label: field.name,
          child: DdtAppInput(
            controller: controller,
            hint: 'Содержит…',
            variant: DdtInputVariant.compact,
            borderRadius: DdtTheme.inputControlBorderRadius,
          ),
        );
    }
  }

  bool _hasActiveFilters(TasksState state) {
    final allStatuses = state.boardStatuses.every(state.statusFilters.contains);
    return state.searchQuery.trim().isNotEmpty ||
        !allStatuses ||
        state.priorityFilter != null ||
        state.typeFilter != null ||
        state.componentFilters.isNotEmpty ||
        state.fieldFilters.values.any((filter) => filter.isActive) ||
        state.authorFilter != null ||
        state.executorFilter != null ||
        state.responsibleFilter != null ||
        state.dateFilters.isActive ||
        state.archiveFilter != null ||
        state.overdueFilter != null ||
        state.sortOption != TasksSortOption.deadlineAsc ||
        state.showArchived;
  }

  @override
  Widget build(BuildContext context) {
    final dividerColor = DdtTheme.sidePanelDivider(context);

    return BlocConsumer<TasksBloc, TasksState>(
      listenWhen: (previous, current) =>
          previous.searchQuery != current.searchQuery ||
          previous.fieldFilters != current.fieldFilters,
      listener: (context, state) {
        _syncSearchFromBloc(state.searchQuery);
        _syncFieldControllers(state);
      },
      buildWhen: (previous, current) =>
          previous.searchQuery != current.searchQuery ||
          previous.statusFilters != current.statusFilters ||
          previous.priorityFilter != current.priorityFilter ||
          previous.typeFilter != current.typeFilter ||
          previous.authorFilter != current.authorFilter ||
          previous.executorFilter != current.executorFilter ||
          previous.responsibleFilter != current.responsibleFilter ||
          previous.dateFilters != current.dateFilters ||
          previous.archiveFilter != current.archiveFilter ||
          previous.overdueFilter != current.overdueFilter ||
          previous.sortOption != current.sortOption ||
          previous.showArchived != current.showArchived ||
          previous.taskTypes != current.taskTypes ||
          previous.queueFields != current.queueFields ||
          previous.queueComponents != current.queueComponents ||
          previous.componentFilters != current.componentFilters ||
          previous.fieldFilters != current.fieldFilters ||
          previous.statuses != current.statuses ||
          previous.filteredTasks.length != current.filteredTasks.length,
      builder: (context, state) {
        final statusOptions = [
          for (final status in state.boardStatuses)
            DdtFilterOption(key: status.value, label: status.label),
        ];
        final selectedStatuses = {
          for (final status in state.statusFilters) status.value,
        };
        final allStatusesSelected = state.boardStatuses.every(
          state.statusFilters.contains,
        );

        final priorityOptions = [
          const DdtFilterOption(key: '', label: 'Все приоритеты'),
          for (final priority in TaskPriority.values)
            DdtFilterOption(key: priority.value, label: priority.label),
        ];
        final selectedPriority = {
          if (state.priorityFilter != null) state.priorityFilter!.value else '',
        };

        final typeOptions = [
          const DdtFilterOption(key: '', label: 'Все типы'),
          for (final type in state.taskTypes)
            DdtFilterOption(key: '${type.id}', label: type.name),
        ];
        final selectedType = {
          if (state.typeFilter != null) '${state.typeFilter}' else '',
        };

        final sortOptions = [
          for (final option in TasksSortOption.values)
            DdtFilterOption(key: option.name, label: option.label),
        ];
        final selectedSort = {state.sortOption.name};

        return DdtSectionSidebarPane(
          pinned: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.onCreatePressed != null) ...[
                DdtSectionSidebarField(
                  gapAbove: false,
                  child: DdtPanelPrimaryButton(
                    label: 'Создать',
                    icon: DdtIcons.add,
                    onPressed: widget.onCreatePressed!,
                  ),
                ),
                SizedBox(height: DdtSectionSidebar.afterPrimaryButtonGap),
              ],
              const DdtSectionSidebarTitle(),
            ],
          ),
          children: [
            DdtSectionSidebarField(
              label: 'Поиск',
              gapAbove: false,
              child: DdtAppInput(
                hint: 'Поиск по названию',
                controller: _searchController,
                type: InputType.search,
                variant: DdtInputVariant.compact,
                prefixIcon: DdtIcons.search,
                borderRadius: DdtTheme.inputControlBorderRadius,
              ),
            ),
            DdtSectionSidebarField(
              label: 'Статус',
              child: DdtSearchableFilterDropdown(
                summary: ddtFilterSelectionSummary(
                  selectedStatuses,
                  statusOptions,
                  emptyLabel: 'Все статусы',
                ),
                active: !allStatusesSelected,
                options: statusOptions,
                selected: selectedStatuses,
                emptyLabel: 'Нет статусов',
                onSelected: (key) {
                  final status = _statusFromKey(key);
                  if (status != null) {
                    context.read<TasksBloc>().add(
                      TasksStatusFilterToggled(status),
                    );
                  }
                },
              ),
            ),
            DdtSectionSidebarField(
              label: 'Приоритет',
              child: DdtSearchableFilterDropdown(
                summary: state.priorityFilter?.label ?? 'Все приоритеты',
                active: state.priorityFilter != null,
                options: priorityOptions,
                selected: selectedPriority,
                multi: false,
                onSelected: (key) {
                  context.read<TasksBloc>().add(
                    TasksPriorityFilterChanged(_priorityFromKey(key)),
                  );
                },
              ),
            ),
            if (state.taskTypes.isNotEmpty)
              DdtSectionSidebarField(
                label: 'Тип',
                child: DdtSearchableFilterDropdown(
                  summary:
                      state.taskTypes
                          .where((t) => t.id == state.typeFilter)
                          .map((t) => t.name)
                          .firstOrNull ??
                      'Все типы',
                  active: state.typeFilter != null,
                  options: typeOptions,
                  selected: selectedType,
                  multi: false,
                  onSelected: (key) {
                    final typeId = key.isEmpty ? null : int.tryParse(key);
                    context.read<TasksBloc>().add(
                      TasksTypeFilterChanged(typeId),
                    );
                  },
                ),
              ),
            if (state.queueComponents.isNotEmpty)
              DdtSectionSidebarField(
                label: 'Компоненты',
                child: DdtSearchableFilterDropdown(
                  summary: _componentSummary(state),
                  active: state.componentFilters.isNotEmpty,
                  options: [
                    for (final component in state.queueComponents)
                      if (component.id != null)
                        DdtFilterOption(
                          key: '${component.id}',
                          label: component.name,
                        ),
                  ],
                  selected: {for (final id in state.componentFilters) '$id'},
                  emptyLabel: 'Нет компонентов',
                  onSelected: (key) {
                    final id = int.tryParse(key);
                    if (id == null) return;
                    context.read<TasksBloc>().add(
                      TasksComponentFilterToggled(id),
                    );
                  },
                ),
              ),
            for (final field in state.queueFields)
              if (field.id != null) _fieldFilter(context, state, field),
            _PersonFilterField(
              label: 'Исполнитель',
              emptyLabel: 'Все исполнители',
              userId: state.executorFilter,
              onChanged: (userId) => context.read<TasksBloc>().add(
                TasksExecutorFilterChanged(userId),
              ),
            ),
            _PersonFilterField(
              label: 'Автор',
              emptyLabel: 'Все авторы',
              userId: state.authorFilter,
              onChanged: (userId) => context.read<TasksBloc>().add(
                TasksAuthorFilterChanged(userId),
              ),
            ),
            _PersonFilterField(
              label: 'Ответственный',
              emptyLabel: 'Все ответственные',
              userId: state.responsibleFilter,
              onChanged: (userId) => context.read<TasksBloc>().add(
                TasksResponsibleFilterChanged(userId),
              ),
            ),
            for (final field in TaskDateField.values)
              _DateFilterField(
                field: field,
                start: state.dateFilters.bounds(field).$1,
                end: state.dateFilters.bounds(field).$2,
              ),
            _YesNoFilterField(
              label: 'В архиве',
              value: state.archiveFilter,
              onChanged: (value) => context.read<TasksBloc>().add(
                TasksArchiveFilterChanged(value),
              ),
            ),
            _YesNoFilterField(
              label: 'Просрочен дедлайн',
              value: state.overdueFilter,
              onChanged: (value) => context.read<TasksBloc>().add(
                TasksOverdueFilterChanged(value),
              ),
            ),
            DdtSectionSidebarField(
              label: 'Сортировка',
              child: DdtSearchableFilterDropdown(
                summary: state.sortOption.label,
                active: state.sortOption != TasksSortOption.deadlineAsc,
                options: sortOptions,
                selected: selectedSort,
                multi: false,
                onSelected: (key) {
                  final option = _sortFromKey(key);
                  if (option != null) {
                    context.read<TasksBloc>().add(
                      TasksSortOptionChanged(option),
                    );
                  }
                },
              ),
            ),
            if (!context.read<TasksBloc>().archivedOnly) ...[
              SizedBox(height: DdtSectionSidebar.fieldGap),
              _ShowArchivedSwitch(enabled: state.showArchived),
            ],
            SizedBox(height: DdtSectionSidebar.blockGap),
            Divider(
              height: 1,
              thickness: DdtTheme.borderWidth,
              color: dividerColor,
            ),
            SizedBox(height: DdtSectionSidebar.afterDividerGap),
            DdtSectionSidebarField(
              gapAbove: false,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 9.h),
                decoration: BoxDecoration(
                  color: DdtTheme.inputFillColor(context),
                  borderRadius: DdtTheme.inputControlBorderRadius,
                  border: Border.all(
                    color: DdtTheme.borderSubtle(context),
                    width: DdtTheme.borderWidth,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Найдено задач',
                      style: DdtTheme.style(
                        fontSize: DdtTypography.labelSmallSize,
                        fontWeight: FontWeight.w500,
                        color: DdtTheme.textMuted(context),
                      ),
                    ),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 7.w,
                        vertical: 2.h,
                      ),
                      decoration: BoxDecoration(
                        color: DdtTheme.primaryColor.withValues(
                          alpha: Theme.of(context).brightness == Brightness.dark
                              ? 0.20
                              : 0.10,
                        ),
                        borderRadius: DdtTheme.badgeBorderRadius,
                      ),
                      child: Text(
                        '${state.filteredTasks.length}',
                        style: DdtTheme.style(
                          fontSize: DdtTypography.captionSize,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).brightness == Brightness.dark
                              ? DdtTheme.accentColor
                              : DdtTheme.primaryColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_hasActiveFilters(state))
              DdtSectionSidebarField(
                child: Button(
                  text: 'Сбросить фильтры',
                  type: ButtonType.outlined,
                  width: double.infinity,
                  onPressed: () =>
                      context.read<TasksBloc>().add(const TasksFiltersReset()),
                  borderRadius: DdtTheme.inputControlBorderRadius,
                ),
              ),
            DdtSectionSidebarField(
              child: DdtPanelPrimaryButton(
                label: 'Экспорт',
                icon: DdtIcons.download,
                onPressed: () => showTasksExportPanel(context: context),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PersonFilterField extends StatelessWidget {
  const _PersonFilterField({
    required this.label,
    required this.emptyLabel,
    required this.userId,
    required this.onChanged,
  });

  final String label;
  final String emptyLabel;
  final int? userId;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<UserProfile>>(
      future: loadDirectoryUsers(),
      builder: (context, snapshot) {
        final users = snapshot.data ?? const <UserProfile>[];
        final selected = directoryUserById(users, userId);
        final loading =
            snapshot.connectionState == ConnectionState.waiting &&
            users.isEmpty;
        final summary = userId == null
            ? emptyLabel
            : (selected?.label ?? (loading ? 'Загрузка…' : 'Пользователь'));

        return DdtSectionSidebarField(
          label: label,
          child: DdtSearchableFilterDropdown(
            summary: summary,
            active: userId != null,
            options: [
              DdtFilterOption(
                key: '',
                label: emptyLabel,
                leading: (_) => const DdtFilterUserAvatar(),
              ),
              for (final user in users)
                DdtFilterOption(
                  key: '${user.id}',
                  label: user.label,
                  searchText: '${user.label} ${user.email}',
                  leading: (_) => DdtFilterUserAvatar(
                    userId: user.id,
                    email: user.email,
                    name: user.label,
                    avatarVersion: user.avatarVersion,
                  ),
                ),
            ],
            selected: {if (userId != null) '$userId' else ''},
            multi: false,
            emptyLabel: loading ? 'Загрузка…' : 'Нет пользователей',
            onSelected: (key) =>
                onChanged(key.isEmpty ? null : int.tryParse(key)),
          ),
        );
      },
    );
  }
}

class _DateFilterField extends StatelessWidget {
  const _DateFilterField({
    required this.field,
    required this.start,
    required this.end,
  });

  final TaskDateField field;
  final DateTime? start;
  final DateTime? end;

  @override
  Widget build(BuildContext context) {
    return DdtSectionSidebarField(
      label: field.label,
      child: Builder(
        builder: (anchorContext) {
          return DdtFilterDropdownAnchor(
            label: _dateFilterLabel(start, end),
            active: start != null,
            icon: DdtIcons.calendar,
            onTap: () {
              final today = DateTime.now();
              showAnalyticsPeriodCalendar(
                context: context,
                anchorContext: anchorContext,
                start: start,
                end: end,
                firstDate: DateTime(today.year - 5),
                lastDate: DateTime(today.year + 5, today.month, today.day),
                onApply: (nextStart, nextEnd) {
                  context.read<TasksBloc>().add(
                    TasksDateFilterChanged(field, nextStart, nextEnd),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

String _dateFilterLabel(DateTime? start, DateTime? end) {
  if (start == null) return 'Все даты';
  final from = formatTaskDate(start);
  if (end == null ||
      (start.year == end.year &&
          start.month == end.month &&
          start.day == end.day)) {
    return from;
  }
  return '$from — ${formatTaskDate(end)}';
}

class _YesNoFilterField extends StatelessWidget {
  const _YesNoFilterField({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool? value;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    final key = switch (value) {
      true => 'yes',
      false => 'no',
      null => '',
    };
    return DdtSectionSidebarField(
      label: label,
      child: DdtSearchableFilterDropdown(
        summary: switch (key) {
          'yes' => 'Да',
          'no' => 'Нет',
          _ => 'Все',
        },
        active: value != null,
        multi: false,
        options: const [
          DdtFilterOption(key: '', label: 'Все'),
          DdtFilterOption(key: 'yes', label: 'Да'),
          DdtFilterOption(key: 'no', label: 'Нет'),
        ],
        selected: {key},
        onSelected: (selected) => onChanged(switch (selected) {
          'yes' => true,
          'no' => false,
          _ => null,
        }),
      ),
    );
  }
}

class _ShowArchivedSwitch extends StatelessWidget {
  const _ShowArchivedSwitch({required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: DdtTheme.inputFillColor(context),
        borderRadius: DdtTheme.inputControlBorderRadius,
        border: Border.all(
          color: DdtTheme.borderSubtle(context),
          width: DdtTheme.borderWidth,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Показывать архивные',
              style: DdtTheme.style(
                fontSize: DdtTypography.labelSize,
                fontWeight: FontWeight.w500,
                color: DdtTheme.taskCardTextPrimary(context),
              ),
            ),
          ),
          SizedBox(width: 8.w),
          DdtSwitch(
            value: enabled,
            onChanged: (value) =>
                context.read<TasksBloc>().add(TasksShowArchivedChanged(value)),
          ),
        ],
      ),
    );
  }
}
