import 'dart:ui';

import 'package:flutter/material.dart';
import '../theme/ddt_typography.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:get_storage/get_storage.dart';
import 'package:go_router/go_router.dart';
import '../theme/ddt_icons.dart';

import '../blocs/analytics/analytics_bloc.dart';
import '../models/analytics_dashboard.dart';
import '../blocs/calendar/calendar_bloc.dart';
import '../blocs/mail/mail_bloc.dart';
import '../models/app_section.dart';
import '../models/space.dart';
import '../models/tasks_view_mode.dart';
import '../router/route_paths.dart';
import '../screens/notes_page.dart';
import '../models/task_access.dart';
import '../services/spaces_api.dart';
import '../services/task_access_api.dart';
import '../theme/ddt_theme.dart';
import 'ddt_adaptive.dart';
import 'ddt_context_menu.dart';
import 'ddt_glass_app_bar.dart';
import 'ddt_filter_dropdown.dart';
import 'ddt_segmented_control.dart';
import '../widgets/ddt_icon.dart';

class DdtAppBarSectionActions extends StatelessWidget {
  const DdtAppBarSectionActions({super.key, required this.section});

  final AppSection section;

  @override
  Widget build(BuildContext context) {
    return switch (section) {
      AppSection.tasks => const _TasksAppBarActions(),
      AppSection.space => const _SpaceAppBarActions(),
      AppSection.mail => const _MailAppBarActions(),
      AppSection.calendar => const _CalendarAppBarActions(),
      AppSection.analytics => const _AnalyticsAppBarActions(),
      AppSection.notes => const _NotesAppBarActions(),
      _ => const SizedBox.shrink(),
    };
  }
}

class _SpaceAppBarActions extends StatefulWidget {
  const _SpaceAppBarActions();

  @override
  State<_SpaceAppBarActions> createState() => _SpaceAppBarActionsState();
}

class _SpaceAppBarActionsState extends State<_SpaceAppBarActions> {
  late final Future<List<Space>> _spaces = spacesApi.fetchSpaces();

  String? _spaceKeyFromLocation(String location) {
    final board = RegExp(
      r'^/space/([^/]+)/(kanban|list|gantt|archive)$',
    ).firstMatch(location);
    if (board != null) return board.group(1);
    final task = RegExp(r'^/space/(.+)-\d+$').firstMatch(location);
    return task?.group(1);
  }

  @override
  Widget build(BuildContext context) {
    // uri.path is the open page. matchedLocation can stay on the shell prefix,
    // so a task opened from kanban or gantt looked like the list.
    final location = GoRouterState.of(context).uri.path;
    final selectedSpaceKey = _spaceKeyFromLocation(location);
    final activeMode = TasksViewMode.fromRoute(location);
    final archiveOpen = RoutePaths.isArchiveRoute(location);
    final compact = DdtAdaptive.isCompact(context);

    return Row(
      mainAxisSize: compact ? MainAxisSize.max : MainAxisSize.min,
      children: [
        if (!compact) ...[
        DdtSegmentedControl<TasksViewMode>(
          segments: const [
            DdtSegmentedControlSegment(
              value: TasksViewMode.kanban,
              label: 'Канбан',
            ),
            DdtSegmentedControlSegment(
              value: TasksViewMode.list,
              label: 'Список',
            ),
            DdtSegmentedControlSegment(
              value: TasksViewMode.gantt,
              label: 'Гант',
            ),
          ],
          selected: archiveOpen ? null : activeMode,
          onChanged: (mode) {
            if (selectedSpaceKey != null) {
              context.go(mode.routePathForSpace(selectedSpaceKey));
            }
          },
        ),
        SizedBox(width: DdtTheme.shellSizeOf(context, 8)),
        _AppBarIconAction(
          tooltip: 'Архив',
          icon: DdtIcons.archive,
          isActive: archiveOpen,
          glassCircle: true,
          onPressed: selectedSpaceKey == null
              ? null
              : () => context.go(RoutePaths.spaceArchiveFor(selectedSpaceKey)),
        ),
        SizedBox(width: DdtTheme.shellSizeOf(context, 8)),
        _AppBarIconAction(
          tooltip: 'Настройки',
          icon: DdtIcons.settings,
          isActive: _queueSettingsOpen(context),
          glassCircle: true,
          onPressed: selectedSpaceKey == null || _queueSettingsOpen(context)
              ? null
              : () => _openQueueSettings(
                  context,
                  RoutePaths.spaceSettingsFor(selectedSpaceKey),
                ),
        ),
        ],
        if (!compact) SizedBox(width: DdtTheme.shellSizeOf(context, 10)),
        if (compact)
          Expanded(
            child: FutureBuilder<List<Space>>(
          future: _spaces,
          builder: (context, snapshot) {
            final spaces = snapshot.data ?? const <Space>[];
            Space? selectedSpace;
            for (final space in spaces) {
              if (space.spaceKey == selectedSpaceKey) {
                selectedSpace = space;
                break;
              }
            }

            final loading = snapshot.connectionState == ConnectionState.waiting;

            return _AppBarFilterDropdown(
              width: DdtAdaptive.isCompact(context) ? null : 220,
              label: loading
                  ? 'Загрузка…'
                  : (selectedSpace?.name ?? 'Пространство'),
              isBusy: loading,
              active: selectedSpaceKey != null,
              options: [
                for (final space in spaces)
                  DdtFilterOption(key: space.spaceKey, label: space.name),
              ],
              selected: selectedSpaceKey != null
                  ? {selectedSpaceKey}
                  : const {},
              emptyLabel: 'Нет пространств',
              onSelected: (key) => context.go(
                archiveOpen
                    ? RoutePaths.spaceArchiveFor(key)
                    : activeMode.routePathForSpace(key),
              ),
            );
          },
            ),
          )
        else
          FutureBuilder<List<Space>>(
            future: _spaces,
            builder: (context, snapshot) {
              final spaces = snapshot.data ?? const <Space>[];
              Space? selectedSpace;
              for (final space in spaces) {
                if (space.spaceKey == selectedSpaceKey) {
                  selectedSpace = space;
                  break;
                }
              }
              final loading =
                  snapshot.connectionState == ConnectionState.waiting;
              return _AppBarFilterDropdown(
                width: 220,
                label: loading
                    ? 'Загрузка…'
                    : (selectedSpace?.name ?? 'Пространство'),
                isBusy: loading,
                active: selectedSpaceKey != null,
                options: [
                  for (final space in spaces)
                    DdtFilterOption(key: space.spaceKey, label: space.name),
                ],
                selected: selectedSpaceKey != null
                    ? {selectedSpaceKey}
                    : const {},
                emptyLabel: 'Нет пространств',
                onSelected: (key) => context.go(
                  archiveOpen
                      ? RoutePaths.spaceArchiveFor(key)
                      : activeMode.routePathForSpace(key),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _NotesAppBarActions extends StatelessWidget {
  const _NotesAppBarActions();

  @override
  Widget build(BuildContext context) {
    return _AppBarIconAction(
      tooltip: 'Создать папку',
      icon: DdtIcons.folder,
      onPressed: () {
        createNotesFolder(context);
      },
    );
  }
}

class _TasksAppBarActions extends StatefulWidget {
  const _TasksAppBarActions();

  @override
  State<_TasksAppBarActions> createState() => _TasksAppBarActionsState();
}

class _TasksAppBarActionsState extends State<_TasksAppBarActions> {
  List<SharedTaskQueue> _queues = const [];

  @override
  void initState() {
    super.initState();
    taskAccessRevision.addListener(_loadQueues);
    _loadQueues();
  }

  @override
  void dispose() {
    taskAccessRevision.removeListener(_loadQueues);
    super.dispose();
  }

  Future<void> _loadQueues() async {
    try {
      final queues = await taskAccessApi.fetchSharedQueues();
      if (!mounted) return;
      setState(() => _queues = queues);
    } catch (_) {
      // Меню очередей остаётся прежним, пока список не загрузится.
    }
  }

  @override
  Widget build(BuildContext context) {
    // Shell routes expose their own prefix in matchedLocation (`/tasks`),
    // while uri.path is the page that is actually open.
    final location = GoRouterState.of(context).uri.path;
    final ownerKey = RoutePaths.sharedOwnerKeyFromLocation(location);
    final activeMode = TasksViewMode.fromRoute(location);
    final archiveOpen = RoutePaths.isArchiveRoute(location);
    final viewingShared = ownerKey != null;

    String boardPath(TasksViewMode mode) => viewingShared
        ? mode.routePathForOwner(ownerKey)
        : mode.routePath;

    SharedTaskQueue? selectedQueue;
    for (final queue in _queues) {
      if (queue.ownerId.toString() == ownerKey) {
        selectedQueue = queue;
        break;
      }
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_queues.isNotEmpty) ...[
          _AppBarFilterDropdown(
            width: DdtAdaptive.isCompact(context) ? 148 : 220,
            label: selectedQueue?.name ?? 'Личные задачи',
            active: true,
            options: [
              const DdtFilterOption(key: 'mine', label: 'Личные задачи'),
              for (final queue in _queues)
                DdtFilterOption(
                  key: queue.ownerId.toString(),
                  label: queue.name,
                ),
            ],
            selected: {ownerKey ?? 'mine'},
            emptyLabel: 'Нет очередей',
            onSelected: (key) {
              if (key == 'mine') {
                context.go(
                  archiveOpen ? RoutePaths.tasksArchive : activeMode.routePath,
                );
                return;
              }
              context.go(
                archiveOpen
                    ? RoutePaths.sharedArchiveFor(key)
                    : activeMode.routePathForOwner(key),
              );
            },
          ),
          SizedBox(width: DdtTheme.shellSizeOf(context, 8)),
        ],
        DdtSegmentedControl<TasksViewMode>(
          segments: const [
            DdtSegmentedControlSegment(
              value: TasksViewMode.kanban,
              label: 'Канбан',
            ),
            DdtSegmentedControlSegment(
              value: TasksViewMode.list,
              label: 'Список',
            ),
            DdtSegmentedControlSegment(
              value: TasksViewMode.gantt,
              label: 'Гант',
            ),
          ],
          selected: archiveOpen ? null : activeMode,
          onChanged: (mode) => context.go(boardPath(mode)),
        ),
        SizedBox(width: DdtTheme.shellSizeOf(context, 8)),
        _AppBarIconAction(
          tooltip: 'Архив',
          icon: DdtIcons.archive,
          isActive: archiveOpen,
          glassCircle: true,
          onPressed: () => context.go(
            viewingShared
                ? RoutePaths.sharedArchiveFor(ownerKey)
                : RoutePaths.tasksArchive,
          ),
        ),
        if (!viewingShared) ...[
          SizedBox(width: DdtTheme.shellSizeOf(context, 8)),
          _AppBarIconAction(
            tooltip: 'Настройки',
            icon: DdtIcons.settings,
            isActive: _queueSettingsOpen(context),
            glassCircle: true,
            onPressed: _queueSettingsOpen(context)
                ? null
                : () => _openQueueSettings(context, RoutePaths.tasksSettings),
          ),
        ],
      ],
    );
  }
}

bool _queueSettingsOpen(BuildContext context) {
  final route =
      GoRouter.of(context).routerDelegate.currentConfiguration.lastOrNull?.route;
  return route is GoRoute &&
      (route.name == RoutePaths.nameTasksSettings ||
          route.name == RoutePaths.nameSpaceSettings);
}

void _openQueueSettings(BuildContext context, String path) {
  if (_queueSettingsOpen(context)) return;
  context.push(path);
}

class _MailAppBarFolderStats extends StatelessWidget {
  const _MailAppBarFolderStats({this.dense = false});

  final bool dense;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final shell = DdtTheme.shellSizeOf(context, 1);

    return BlocBuilder<MailBloc, MailState>(
      buildWhen: (previous, current) =>
          previous.folders != current.folders ||
          previous.inboxQueryErrorMessage != current.inboxQueryErrorMessage,
      builder: (context, state) {
        final folders = state.folders;
        final hasError = state.inboxQueryErrorMessage != null;
        final borderColor = hasError
            ? DdtTheme.dangerColor.withValues(alpha: 0.55)
            : DdtTheme.borderSubtle(context);
        final inboxValue = folders == null ? '…' : '${folders.inbox}';
        final sentValue = folders == null ? '…' : '${folders.sent}';

        if (dense) {
          final fill = isDark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.white.withValues(alpha: 0.56);
          final edge = hasError
              ? borderColor
              : (isDark
                    ? Colors.white.withValues(alpha: 0.11)
                    : DdtTheme.lightBorderSubtle.withValues(alpha: 0.90));
          final radius = BorderRadius.circular(999);
          Widget glassStat({
            required IconData icon,
            required String label,
            required String value,
          }) {
            return Tooltip(
              message: hasError ? state.inboxQueryErrorMessage! : label,
              child: ClipRRect(
                borderRadius: radius,
                child: DdtTheme.frost(
                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: Container(
                    height: DdtSegmentedControl.barHeight(context),
                    padding: EdgeInsets.symmetric(horizontal: 10 * shell),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: fill,
                      borderRadius: radius,
                      border: Border.all(color: edge, width: DdtTheme.borderWidth),
                    ),
                    child: _MailAppBarStatItem(
                      icon: icon,
                      label: label,
                      value: value,
                      dense: true,
                    ),
                  ),
                ),
              ),
            );
          }

          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              glassStat(
                icon: DdtIcons.inbox,
                label: 'Входящие',
                value: inboxValue,
              ),
              SizedBox(width: 8 * shell),
              glassStat(
                icon: DdtIcons.mail,
                label: 'Отправленные',
                value: sentValue,
              ),
            ],
          );
        }

        final stats = Container(
          padding: EdgeInsets.symmetric(
            horizontal: 10 * shell,
            vertical: 5 * shell,
          ),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.05)
                : Colors.white.withValues(alpha: 0.65),
            borderRadius: DdtTheme.inputControlBorderRadius,
            border: Border.all(color: borderColor, width: DdtTheme.borderWidth),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _MailAppBarStatItem(
                icon: DdtIcons.inbox,
                label: 'Входящие',
                value: inboxValue,
                dense: dense,
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 10 * shell),
                child: Container(
                  width: DdtTheme.borderWidth,
                  height: 12 * shell,
                  color: DdtTheme.borderStrong(context),
                ),
              ),
              _MailAppBarStatItem(
                icon: DdtIcons.mail,
                label: 'Отправленные',
                value: sentValue,
                dense: dense,
              ),
            ],
          ),
        );

        if (hasError) {
          return Tooltip(message: state.inboxQueryErrorMessage!, child: stats);
        }
        return stats;
      },
    );
  }
}

class _MailAppBarStatItem extends StatelessWidget {
  const _MailAppBarStatItem({
    required this.icon,
    required this.label,
    required this.value,
    this.dense = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final shell = DdtTheme.shellSizeOf(context, 1);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DdtIcon(
          icon,
          size: 11 * shell,
          color: isDark ? DdtTheme.accentColor : DdtTheme.primaryColor,
        ),
        SizedBox(width: 5 * shell),
        if (!dense) ...[
          Text(
            '$label:',
            style: DdtTheme.style(
              fontSize: DdtTypography.microSize,
              fontWeight: FontWeight.w500,
              color: DdtTheme.textMuted(context),
            ),
          ),
          SizedBox(width: 4 * shell),
        ],
        Text(
          value,
          style: DdtTheme.style(
            fontSize: DdtTypography.captionSize,
            fontWeight: FontWeight.w600,
            color: DdtTheme.textPrimary(context),
          ),
        ),
      ],
    );
  }
}

class _MailAppBarActions extends StatelessWidget {
  const _MailAppBarActions({this.dense = false});

  final bool dense;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<MailBloc, MailState>(
      buildWhen: (previous, current) =>
          previous.isLoading != current.isLoading ||
          previous.isRefreshingInbox != current.isRefreshingInbox ||
          previous.isSelectionModeActive != current.isSelectionModeActive,
      builder: (context, state) {
        final selectionActive = state.isSelectionModeActive;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _AppBarIconAction(
              tooltip: 'Обновить почту',
              icon: DdtIcons.refresh,
              isBusy: state.isLoading || state.isRefreshingInbox,
              glassCircle: dense,
              onPressed: () => context.read<MailBloc>().add(
                const MailInboxRefreshRequested(showAnimation: true),
              ),
            ),
            SizedBox(width: DdtTheme.shellSizeOf(context, 4)),
            _AppBarIconAction(
              tooltip: selectionActive ? 'Отменить выделение' : 'Выделить',
              icon: DdtIcons.checkCircle,
              isActive: selectionActive,
              glassCircle: dense,
              onPressed: () {
                final bloc = context.read<MailBloc>();
                if (selectionActive) {
                  bloc.add(const MailSelectionCleared());
                } else {
                  bloc.add(const MailSelectionModeEntered());
                }
              },
            ),
            SizedBox(width: DdtTheme.shellSizeOf(context, 10)),
            _MailAppBarFolderStats(dense: dense),
          ],
        );
      },
    );
  }
}

class _AnalyticsAppBarActions extends StatefulWidget {
  const _AnalyticsAppBarActions();

  @override
  State<_AnalyticsAppBarActions> createState() =>
      _AnalyticsAppBarActionsState();
}

class _AnalyticsAppBarActionsState extends State<_AnalyticsAppBarActions> {
  static const _dashboardKindStorageKey = 'analytics_dashboard_kind';
  static const _dashboardSpaceIdStorageKey = 'analytics_space_id';
  static const _dashboardOwnerIdStorageKey = 'analytics_owner_id';

  final _storage = GetStorage('ddt_storage');
  late final Future<List<Space>> _spaces = spacesApi.fetchSpaces();
  List<SharedTaskQueue> _queues = const [];

  @override
  void initState() {
    super.initState();
    taskAccessRevision.addListener(_loadQueues);
    _loadQueues();
  }

  @override
  void dispose() {
    taskAccessRevision.removeListener(_loadQueues);
    super.dispose();
  }

  Future<void> _loadQueues() async {
    try {
      final queues = await taskAccessApi.fetchSharedQueues();
      if (!mounted) return;
      setState(() => _queues = queues);
    } catch (_) {}
  }

  String _selectionKey(AnalyticsState state) {
    return switch (state.dashboardKind) {
      AnalyticsDashboardKind.stp => 'stp',
      AnalyticsDashboardKind.stpItsm => 'stp_itsm',
      AnalyticsDashboardKind.krrWorks => 'krr',
      AnalyticsDashboardKind.tasksPersonal => state.ownerId == null
          ? 'personal'
          : 'shared:${state.ownerId}',
      AnalyticsDashboardKind.tasksSpace => 'space:${state.spaceId ?? 0}',
    };
  }

  String _selectionLabel(AnalyticsState state, List<Space> spaces) {
    return switch (state.dashboardKind) {
      AnalyticsDashboardKind.stp => AnalyticsDashboardKind.stp.title,
      AnalyticsDashboardKind.stpItsm => AnalyticsDashboardKind.stpItsm.title,
      AnalyticsDashboardKind.krrWorks => 'Версии работ КРР МР',
      AnalyticsDashboardKind.tasksPersonal => () {
        final ownerId = state.ownerId;
        if (ownerId == null) return 'Личные задачи';
        for (final queue in _queues) {
          if (queue.ownerId == ownerId) return queue.name;
        }
        return state.dashboard?.spaceName ?? 'Личные задачи';
      }(),
      AnalyticsDashboardKind.tasksSpace => () {
        final id = state.spaceId;
        Space? space;
        for (final item in spaces) {
          if (item.id == id) {
            space = item;
            break;
          }
        }
        final name = space?.name ?? state.dashboard?.spaceName;
        return name != null ? 'Задачи $name' : 'Задачи пространства';
      }(),
    };
  }

  void _selectDashboard(
    BuildContext context, {
    required AnalyticsDashboardKind kind,
    int? spaceId,
    int? ownerId,
  }) {
    _storage.write(_dashboardKindStorageKey, kind.storageKey);
    if (kind == AnalyticsDashboardKind.tasksSpace) {
      _storage.write(_dashboardSpaceIdStorageKey, spaceId);
    } else {
      _storage.remove(_dashboardSpaceIdStorageKey);
    }
    if (kind == AnalyticsDashboardKind.tasksPersonal && ownerId != null) {
      _storage.write(_dashboardOwnerIdStorageKey, ownerId);
    } else {
      _storage.remove(_dashboardOwnerIdStorageKey);
    }
    context.read<AnalyticsBloc>().add(
      AnalyticsDashboardSourceChanged(
        kind: kind,
        spaceId: spaceId,
        ownerId: ownerId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AnalyticsBloc, AnalyticsState>(
      buildWhen: (previous, current) =>
          previous.dashboardKind != current.dashboardKind ||
          previous.spaceId != current.spaceId ||
          previous.ownerId != current.ownerId ||
          previous.dashboard?.spaceName != current.dashboard?.spaceName,
      builder: (context, state) {
        return FutureBuilder<List<Space>>(
          future: _spaces,
          builder: (context, snapshot) {
            final spaces = snapshot.data ?? const <Space>[];
            final selectedKey = _selectionKey(state);
            final label = _selectionLabel(state, spaces);

            final options = [
              const DdtFilterOption(
                key: 'stp',
                label: 'КРР МР — Аналитика СТП',
              ),
              DdtFilterOption(
                key: 'stp_itsm',
                label: AnalyticsDashboardKind.stpItsm.title,
              ),
              const DdtFilterOption(
                key: 'krr',
                label: 'Версии работ КРР МР',
              ),
              const DdtFilterOption(key: 'personal', label: 'Личные задачи'),
              for (final queue in _queues)
                DdtFilterOption(
                  key: 'shared:${queue.ownerId}',
                  label: queue.name,
                ),
              for (final space in spaces)
                DdtFilterOption(
                  key: 'space:${space.id}',
                  label: 'Задачи ${space.name}',
                ),
            ];

            return _AppBarFilterDropdown(
              width: DdtAdaptive.isCompact(context) ? null : 420,
              label: label,
              active: true,
              options: options,
              selected: {selectedKey},
              emptyLabel: 'Нет дашбордов',
              onSelected: (key) {
                if (key == 'stp') {
                  _selectDashboard(context, kind: AnalyticsDashboardKind.stp);
                  return;
                }
                if (key == 'stp_itsm') {
                  _selectDashboard(
                    context,
                    kind: AnalyticsDashboardKind.stpItsm,
                  );
                  return;
                }
                if (key == 'krr') {
                  _selectDashboard(context, kind: AnalyticsDashboardKind.krrWorks);
                  return;
                }
                if (key == 'personal') {
                  _selectDashboard(
                    context,
                    kind: AnalyticsDashboardKind.tasksPersonal,
                  );
                  return;
                }
                if (key.startsWith('shared:')) {
                  final id = int.tryParse(key.substring('shared:'.length));
                  if (id == null) return;
                  _selectDashboard(
                    context,
                    kind: AnalyticsDashboardKind.tasksPersonal,
                    ownerId: id,
                  );
                  return;
                }
                if (key.startsWith('space:')) {
                  final id = int.tryParse(key.substring('space:'.length));
                  if (id == null) return;
                  _selectDashboard(
                    context,
                    kind: AnalyticsDashboardKind.tasksSpace,
                    spaceId: id,
                  );
                }
              },
            );
          },
        );
      },
    );
  }
}

/// Date and previous/next controls centered in the calendar app bar.
class CalendarAppBarDateNav extends StatelessWidget {
  const CalendarAppBarDateNav({super.key});

  @override
  Widget build(BuildContext context) {
    final foregroundColor = DdtTheme.textPrimary(context);

    return BlocBuilder<CalendarBloc, CalendarState>(
      buildWhen: (previous, current) =>
          previous.viewMode != current.viewMode ||
          previous.focusedDate != current.focusedDate,
      builder: (context, state) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _AppBarIconAction(
              tooltip: 'Назад',
              icon: DdtIcons.chevronLeft,
              onPressed: () => context.read<CalendarBloc>().add(
                const CalendarGoPreviousRequested(),
              ),
            ),
            SizedBox(width: DdtTheme.shellSizeOf(context, 8)),
            Text(
              state.titleLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: DdtTheme.style(
                fontSize: DdtTypography.bodyLargeSize,
                fontWeight: FontWeight.w600,
                color: foregroundColor,
              ),
            ),
            SizedBox(width: DdtTheme.shellSizeOf(context, 8)),
            _AppBarIconAction(
              tooltip: 'Вперёд',
              icon: DdtIcons.chevronRight,
              onPressed: () => context.read<CalendarBloc>().add(
                const CalendarGoNextRequested(),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CalendarAppBarActions extends StatelessWidget {
  const _CalendarAppBarActions();

  static const _addCalendarMenuItems = [
    DdtContextMenuItem(
      icon: DdtIcons.calendar,
      label: 'Дополнительный календарь',
      onTap: _noop,
    ),
    DdtContextMenuItem(
      icon: DdtIcons.fileLines,
      label: 'Из файла',
      onTap: _noop,
    ),
    DdtContextMenuItem(
      icon: DdtIcons.globe,
      label: 'Из интернета',
      onTap: _noop,
    ),
    DdtContextMenuItem(icon: DdtIcons.book, label: 'Из каталога', onTap: _noop),
  ];

  static void _noop() {}

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CalendarBloc, CalendarState>(
      buildWhen: (previous, current) =>
          previous.isLoading != current.isLoading ||
          previous.isRefreshing != current.isRefreshing ||
          previous.viewMode != current.viewMode,
      builder: (context, state) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CalendarViewSwitcher(),
          SizedBox(width: DdtTheme.shellSizeOf(context, 8)),
          _AppBarIconAction(
            tooltip: 'Обновить календарь',
            icon: DdtIcons.refresh,
            isBusy: state.isRefreshing || state.isLoading,
            onPressed: () => context.read<CalendarBloc>().add(
              const CalendarEventsRefreshRequested(showAnimation: true),
            ),
          ),
          SizedBox(width: DdtTheme.shellSizeOf(context, 4)),
          const _AppBarIconAction(
            tooltip: 'Добавить календарь',
            icon: DdtIcons.calendarPlus,
            glassCircle: true,
            contextMenuItems: _addCalendarMenuItems,
          ),
        ],
      ),
    );
  }
}

class _AppBarFilterDropdown extends StatelessWidget {
  const _AppBarFilterDropdown({
    required this.width,
    required this.label,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.isBusy = false,
    this.active = false,
    this.emptyLabel = 'Нет значений',
  });

  final double? width;
  final String label;
  final List<DdtFilterOption> options;
  final Set<String> selected;
  final ValueChanged<String> onSelected;
  final bool isBusy;
  final bool active;
  final String emptyLabel;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final fixed = width;
        final bounded = constraints.maxWidth.isFinite;
        final menuWidth = fixed == null
            ? (bounded ? constraints.maxWidth : 280.0)
            : DdtTheme.shellSizeOf(context, fixed);
        return SizedBox(
      width: fixed == null ? (bounded ? constraints.maxWidth : null) : menuWidth,
      height: kDdtCompactFilterDropdownHeight,
      child: Builder(
        builder: (anchorContext) {
          return DdtFilterDropdownAnchor(
            label: label,
            active: active,
            compact: true,
            frosted: fixed == null,
            onTap: isBusy
                ? () {}
                : () => showDdtSearchableFilterMenu(
                    context: context,
                    anchorContext: anchorContext,
                    options: options,
                    selected: selected,
                    onSelected: onSelected,
                    multi: false,
                    emptyLabel: emptyLabel,
                    menuWidth: menuWidth,
                  ),
          );
        },
      ),
    );
      },
    );
  }
}

class _AppBarIconAction extends StatefulWidget {
  const _AppBarIconAction({
    required this.tooltip,
    required this.icon,
    this.onPressed,
    this.contextMenuItems,
    this.isBusy = false,
    this.isActive = false,
    this.glassCircle = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final List<DdtContextMenuItem>? contextMenuItems;
  final bool isBusy;
  final bool isActive;
  final bool glassCircle;

  @override
  State<_AppBarIconAction> createState() => _AppBarIconActionState();
}

class _AppBarIconActionState extends State<_AppBarIconAction> {
  final _anchorKey = GlobalKey();
  bool _hovered = false;

  void _handlePressed() {
    if (widget.contextMenuItems != null) {
      showDdtContextMenu(
        context: context,
        anchorKey: _anchorKey,
        items: widget.contextMenuItems!,
        placement: DdtContextMenuPlacement.belowCenter,
      );
      return;
    }

    widget.onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foregroundColor = widget.isActive
        ? (isDark ? DdtTheme.accentColor : DdtTheme.primaryColor)
        : (_hovered
              ? DdtTheme.textPrimary(context)
              : DdtTheme.textSecondary(context));
    final iconSize = DdtGlassAppBar.actionIconSizeOf(context);

    final onPressed = widget.isBusy ? null : _handlePressed;
    final icon = widget.isBusy
        ? SizedBox(
            width: iconSize,
            height: iconSize,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: foregroundColor.withValues(alpha: 0.7),
            ),
          )
        : DdtIcon(widget.icon, color: foregroundColor, size: iconSize);

    final bgColor = widget.isActive
        ? DdtTheme.primaryColor.withValues(alpha: isDark ? 0.22 : 0.10)
        : (_hovered
              ? (isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : const Color(0xFFF1F5F9))
              : Colors.transparent);

    final diameter = DdtSegmentedControl.barHeight(context);
    final glassFill = widget.isActive
        ? DdtTheme.primaryColor.withValues(alpha: isDark ? 0.22 : 0.12)
        : (isDark
              ? Colors.white.withValues(alpha: _hovered ? 0.10 : 0.05)
              : Colors.white.withValues(alpha: _hovered ? 0.72 : 0.56));
    final glassBorder = widget.isActive
        ? DdtTheme.primaryColor.withValues(alpha: isDark ? 0.35 : 0.22)
        : (isDark
              ? Colors.white.withValues(alpha: 0.11)
              : DdtTheme.lightBorderSubtle.withValues(alpha: 0.90));
    final button = IconButton(
      tooltip: widget.tooltip,
      visualDensity: widget.glassCircle
          ? VisualDensity.standard
          : VisualDensity.compact,
      padding: widget.glassCircle
          ? EdgeInsets.zero
          : DdtGlassAppBar.actionIconButtonPadding(context),
      constraints: widget.glassCircle
          ? BoxConstraints.tightFor(width: diameter, height: diameter)
          : DdtGlassAppBar.actionIconButtonConstraints(context),
      onPressed: onPressed,
      icon: icon,
    );
    final buttonBody = widget.glassCircle
        ? SizedBox(
            width: diameter,
            height: diameter,
            child: ClipOval(
              child: DdtTheme.frost(
                filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: glassFill,
                    border: Border.all(color: glassBorder, width: DdtTheme.borderWidth),
                  ),
                  child: button,
                ),
              ),
            ),
          )
        : Container(
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: DdtTheme.inputControlBorderRadius,
              border: Border.all(
                color: widget.isActive
                    ? DdtTheme.primaryColor.withValues(
                        alpha: isDark ? 0.35 : 0.22,
                      )
                    : Colors.transparent,
                    width: DdtTheme.borderWidth,
              ),
            ),
            child: button,
          );

    return KeyedSubtree(
      key: _anchorKey,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: buttonBody,
      ),
    );
  }
}

/// Day / week / month switch shared by the app bar and the phone dock.
class CalendarViewSwitcher extends StatelessWidget {
  const CalendarViewSwitcher({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CalendarBloc, CalendarState>(
      buildWhen: (previous, current) => previous.viewMode != current.viewMode,
      builder: (context, state) {
        final compact = DdtAdaptive.isCompact(context);
        return DdtSegmentedControl<CalendarViewMode>(
          segments: [
            const DdtSegmentedControlSegment(
              value: CalendarViewMode.day,
              label: 'День',
              icon: DdtIcons.clock,
            ),
            if (!compact)
              const DdtSegmentedControlSegment(
                value: CalendarViewMode.week,
                label: 'Неделя',
                icon: DdtIcons.calendar,
              ),
            const DdtSegmentedControlSegment(
              value: CalendarViewMode.month,
              label: 'Месяц',
              icon: DdtIcons.calendarPlus,
            ),
          ],
          selected: state.viewMode,
          onChanged: (mode) =>
              context.read<CalendarBloc>().add(CalendarViewModeChanged(mode)),
        );
      },
    );
  }
}

/// Format switcher floating above the phone navigation bar.
class CalendarMobileViewBar extends StatelessWidget {
  const CalendarMobileViewBar({super.key});

  static const double navGap = 4;
  static const double reserve = 56;

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(bottom: navGap),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CalendarViewSwitcher(),
          _CalendarRefreshAction(),
          _CalendarAddAction(),
        ],
      ),
    );
  }
}

class _CalendarRefreshAction extends StatelessWidget {
  const _CalendarRefreshAction();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CalendarBloc, CalendarState>(
      buildWhen: (previous, current) =>
          previous.isLoading != current.isLoading ||
          previous.isRefreshing != current.isRefreshing,
      builder: (context, state) {
        return Padding(
          padding: EdgeInsets.only(left: DdtTheme.shellSizeOf(context, 8)),
          child: _AppBarIconAction(
            tooltip: 'Обновить календарь',
            icon: DdtIcons.refresh,
            isBusy: state.isRefreshing || state.isLoading,
            glassCircle: true,
            onPressed: () => context.read<CalendarBloc>().add(
              const CalendarEventsRefreshRequested(showAnimation: true),
            ),
          ),
        );
      },
    );
  }
}

class _CalendarAddAction extends StatelessWidget {
  const _CalendarAddAction();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: DdtTheme.shellSizeOf(context, 4)),
      child: const _AppBarIconAction(
        tooltip: 'Добавить календарь',
        icon: DdtIcons.calendarPlus,
        glassCircle: true,
        contextMenuItems: _CalendarAppBarActions._addCalendarMenuItems,
      ),
    );
  }
}

/// View switcher and archive button floating over the task list.
class TasksMobileViewBar extends StatelessWidget {
  const TasksMobileViewBar({super.key});

  static const double navGap = 4;
  static const double reserve = 56;

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(bottom: navGap),
      child: _TasksAppBarActions(),
    );
  }
}

/// Refresh, selection and folder counts floating over the message list.
class MailMobileDock extends StatelessWidget {
  const MailMobileDock({super.key});

  static const double reserve = 56;

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(bottom: TasksMobileViewBar.navGap),
      child: _MailAppBarActions(dense: true),
    );
  }
}
