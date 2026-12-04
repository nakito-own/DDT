part of 'tasks_bloc.dart';

sealed class TasksEvent extends Equatable {
  const TasksEvent();

  @override
  List<Object?> get props => [];
}

/// Загрузить доску при открытии раздела задач.
final class TasksBoardLoadRequested extends TasksEvent {
  const TasksBoardLoadRequested({this.reset = false});

  /// Сбросить текущие задачи до ответа сервера. Нужно при смене пространства,
  /// чтобы на экране не оставались задачи предыдущего ключа.
  final bool reset;

  @override
  List<Object?> get props => [reset];
}

/// Очистить доску при логауте / истечении сессии.
final class TasksBoardCleared extends TasksEvent {
  const TasksBoardCleared();
}

/// Переключить режим отображения (kanban / list / gantt).
final class TasksViewModeChanged extends TasksEvent {
  const TasksViewModeChanged(this.mode);

  final TasksViewMode mode;

  @override
  List<Object?> get props => [mode];
}

/// Запомнить пространство и вид его доски в корневом блоке.
final class TasksSpaceContextChanged extends TasksEvent {
  const TasksSpaceContextChanged({
    required this.spaceKey,
    required this.viewMode,
  });

  final String spaceKey;
  final TasksViewMode viewMode;

  @override
  List<Object?> get props => [spaceKey, viewMode];
}

/// Изменить строку поиска.
final class TasksSearchQueryChanged extends TasksEvent {
  const TasksSearchQueryChanged(this.query);

  final String query;

  @override
  List<Object?> get props => [query];
}

/// Включить/выключить фильтр по статусу.
final class TasksStatusFilterToggled extends TasksEvent {
  const TasksStatusFilterToggled(this.status);

  final TaskStatus status;

  @override
  List<Object?> get props => [status];
}

/// Установить фильтр по приоритету (null = сбросить).
final class TasksPriorityFilterChanged extends TasksEvent {
  const TasksPriorityFilterChanged(this.priority);

  final TaskPriority? priority;

  @override
  List<Object?> get props => [priority];
}

/// Установить фильтр по типу задачи (null = сбросить).
final class TasksTypeFilterChanged extends TasksEvent {
  const TasksTypeFilterChanged(this.typeId);

  final int? typeId;

  @override
  List<Object?> get props => [typeId];
}

final class TasksComponentFilterToggled extends TasksEvent {
  const TasksComponentFilterToggled(this.componentId);

  final int componentId;

  @override
  List<Object?> get props => [componentId];
}

final class TasksFieldFilterChanged extends TasksEvent {
  const TasksFieldFilterChanged(this.fieldId, this.filter);

  final int fieldId;
  final TaskFieldFilter? filter;

  @override
  List<Object?> get props => [fieldId, filter];
}

/// Установить фильтр по автору (null = все авторы).
final class TasksAuthorFilterChanged extends TasksEvent {
  const TasksAuthorFilterChanged(this.userId);

  final int? userId;

  @override
  List<Object?> get props => [userId];
}

/// Установить фильтр по исполнителю (null = все исполнители).
final class TasksExecutorFilterChanged extends TasksEvent {
  const TasksExecutorFilterChanged(this.userId);

  final int? userId;

  @override
  List<Object?> get props => [userId];
}

/// Установить фильтр по ответственному (null = все ответственные).
final class TasksResponsibleFilterChanged extends TasksEvent {
  const TasksResponsibleFilterChanged(this.userId);

  final int? userId;

  @override
  List<Object?> get props => [userId];
}

/// В архиве: null — не фильтровать, true — только архив, false — без архива.
final class TasksArchiveFilterChanged extends TasksEvent {
  const TasksArchiveFilterChanged(this.archived);

  final bool? archived;

  @override
  List<Object?> get props => [archived];
}

/// Просрочен дедлайн: null — не фильтровать.
final class TasksOverdueFilterChanged extends TasksEvent {
  const TasksOverdueFilterChanged(this.overdue);

  final bool? overdue;

  @override
  List<Object?> get props => [overdue];
}

/// Период по одной из дат задачи. Оба края null снимают фильтр.
final class TasksDateFilterChanged extends TasksEvent {
  const TasksDateFilterChanged(this.field, this.start, this.end);

  final TaskDateField field;
  final DateTime? start;
  final DateTime? end;

  @override
  List<Object?> get props => [field, start, end];
}

/// Изменить вариант сортировки.
final class TasksSortOptionChanged extends TasksEvent {
  const TasksSortOptionChanged(this.option);

  final TasksSortOption option;

  @override
  List<Object?> get props => [option];
}

/// Показывать архивные задачи рядом с обычными.
final class TasksShowArchivedChanged extends TasksEvent {
  const TasksShowArchivedChanged(this.enabled);

  final bool enabled;

  @override
  List<Object?> get props => [enabled];
}

/// Сбросить все фильтры и сортировку.
final class TasksFiltersReset extends TasksEvent {
  const TasksFiltersReset();
}

/// Создать новую задачу.
final class TaskCreateRequested extends TasksEvent {
  const TaskCreateRequested(this.draft);

  final Task draft;

  @override
  List<Object?> get props => [draft];
}

/// Обновить существующую задачу.
final class TaskUpdateRequested extends TasksEvent {
  const TaskUpdateRequested({required this.original, required this.updated});

  final Task original;
  final Task updated;

  @override
  List<Object?> get props => [original, updated];
}

/// Синхронизировать задачу с уже сохранённым серверным состоянием.
final class TaskServerSnapshotReceived extends TasksEvent {
  const TaskServerSnapshotReceived(this.task);

  final Task task;

  @override
  List<Object?> get props => [task];
}

/// Переместить задачу между колонками или внутри колонки (optimistic move).
final class TaskMoveRequested extends TasksEvent {
  const TaskMoveRequested({
    required this.task,
    required this.from,
    required this.to,
    this.toIndex,
  });

  final Task task;
  final TaskStatus from;
  final TaskStatus to;
  final int? toIndex;

  @override
  List<Object?> get props => [task, from, to, toIndex];
}

/// Перенести задачу в архив.
final class TaskArchiveRequested extends TasksEvent {
  const TaskArchiveRequested({required this.task, required this.status});

  final Task task;
  final TaskStatus status;

  @override
  List<Object?> get props => [task, status];
}
