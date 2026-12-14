import 'dart:typed_data';

import '../models/queue_settings.dart';
import '../models/space.dart';
import '../models/task.dart';
import '../models/task_ref.dart';
import '../services/directory_users.dart';
import '../services/spaces_api.dart';
import '../widgets/ddt_markdown_body.dart';
import 'task_formatters.dart';
import 'xlsx_workbook.dart';

class TaskExportColumn {
  const TaskExportColumn(this.id, this.label, {this.required = false});

  final String id;
  final String label;
  final bool required;
}

class TaskExportTable {
  const TaskExportTable({required this.headers, required this.rows});

  final List<String> headers;
  final List<List<String>> rows;
}

class TaskExportLookups {
  const TaskExportLookups({
    this.users = const {},
    this.spacesById = const {},
    this.spacesByKey = const {},
  });

  final Map<int, String> users;
  final Map<int, String> spacesById;
  final Map<String, String> spacesByKey;

  String userName(int? id) {
    if (id == null) return '';
    return users[id] ?? '';
  }

  String spaceName({int? id, String? key}) {
    if (id != null) {
      final byId = spacesById[id];
      if (byId != null && byId.isNotEmpty) return byId;
    }
    if (key != null && key.isNotEmpty) {
      return spacesByKey[key] ?? key;
    }
    return '';
  }
}

const taskExportSystemColumns = <TaskExportColumn>[
  TaskExportColumn('key', 'Ключ', required: true),
  TaskExportColumn('title', 'Название', required: true),
  TaskExportColumn('description', 'Описание'),
  TaskExportColumn('status', 'Статус', required: true),
  TaskExportColumn('type', 'Тип', required: true),
  TaskExportColumn('priority', 'Приоритет'),
  TaskExportColumn('author', 'Автор', required: true),
  TaskExportColumn('executor', 'Исполнитель', required: true),
  TaskExportColumn('responsible', 'Ответственный'),
  TaskExportColumn('owner', 'Владелец'),
  TaskExportColumn('space', 'Пространство'),
  TaskExportColumn('components', 'Компоненты'),
  TaskExportColumn('parent', 'Родитель'),
  TaskExportColumn('children', 'Дочерние'),
  TaskExportColumn('links', 'Ссылки'),
  TaskExportColumn('comments', 'Комментарии'),
  TaskExportColumn('timeSet', 'Дата постановки', required: true),
  TaskExportColumn('timeStart', 'Начало'),
  TaskExportColumn('timeEnd', 'Окончание'),
  TaskExportColumn('deadline', 'Дедлайн'),
  TaskExportColumn('archive', 'В архиве'),
  TaskExportColumn('createdAt', 'Создана'),
  TaskExportColumn('updatedAt', 'Обновлена'),
];

List<TaskExportColumn> taskExportColumns({
  required List<QueueField> queueFields,
  required Iterable<Task> tasks,
}) {
  final columns = List<TaskExportColumn>.of(taskExportSystemColumns);
  final seen = <int>{};
  void addField(int id, String name) {
    if (!seen.add(id)) return;
    final label = name.trim().isEmpty ? 'Поле $id' : name.trim();
    columns.add(TaskExportColumn('field:$id', label));
  }

  for (final field in queueFields) {
    final id = field.id;
    if (id == null) continue;
    addField(id, field.name);
  }
  for (final task in tasks) {
    for (final field in task.fieldValues) {
      addField(field.fieldId, field.name);
    }
  }
  return columns;
}

TaskExportTable buildTaskExportTable({
  required List<Task> tasks,
  required List<TaskExportColumn> columns,
  required TaskExportLookups lookups,
}) {
  return TaskExportTable(
    headers: [for (final column in columns) column.label],
    rows: [
      for (final task in tasks)
        [for (final column in columns) taskExportCell(task, column, lookups)],
    ],
  );
}

String taskExportCell(
  Task task,
  TaskExportColumn column,
  TaskExportLookups lookups,
) {
  if (column.id.startsWith('field:')) {
    final id = int.tryParse(column.id.substring(6));
    if (id == null) return '';
    for (final field in task.fieldValues) {
      if (field.fieldId == id) return _fieldText(field, lookups);
    }
    return '';
  }

  return switch (column.id) {
    'key' => task.displayKey,
    'title' => task.title,
    'description' => DdtMarkdownBody.plainTextPreview(task.description),
    'status' => task.status.label,
    'type' => task.type?.name ?? '',
    'priority' => task.priority?.label ?? '',
    'author' => lookups.userName(task.authorId),
    'executor' => lookups.userName(task.executorId),
    'responsible' => lookups.userName(task.responsibleId),
    'owner' => lookups.userName(task.ownerId),
    'space' => lookups.spaceName(id: task.spaceId, key: task.spaceKey),
    'components' =>
      task.components
          .map((item) => item.name.trim())
          .where((name) => name.isNotEmpty)
          .join(', '),
    'parent' => _taskRefLabel(task.parent),
    'children' =>
      task.children
          .map(_taskRefLabel)
          .where((item) => item.isNotEmpty)
          .join(', '),
    'links' =>
      (task.links ?? const [])
          .map((link) {
            final title = link.title?.trim() ?? '';
            if (title.isEmpty) return link.url;
            return '$title (${link.url})';
          })
          .join('\n'),
    'comments' =>
      task.comments
          .map((comment) {
            final author = lookups.userName(comment.authorId);
            final text = comment.text.trim();
            if (author.isEmpty) return text;
            if (text.isEmpty) return author;
            return '$author: $text';
          })
          .where((line) => line.isNotEmpty)
          .join('\n'),
    'timeSet' => formatTaskDateTime(task.timeSet),
    'timeStart' =>
      task.timeStart == null ? '' : formatTaskDateTime(task.timeStart!),
    'timeEnd' => task.timeEnd == null ? '' : formatTaskDateTime(task.timeEnd!),
    'deadline' => task.deadline == null ? '' : formatTaskDate(task.deadline!),
    'archive' => task.archive ? 'Да' : 'Нет',
    'createdAt' =>
      task.createdAt == null ? '' : formatTaskDateTime(task.createdAt!),
    'updatedAt' =>
      task.updatedAt == null ? '' : formatTaskDateTime(task.updatedAt!),
    _ => '',
  };
}

String taskExportFilename(DateTime now) {
  final day = now.day.toString().padLeft(2, '0');
  final month = now.month.toString().padLeft(2, '0');
  return 'Задачи $day.$month.${now.year}.xlsx';
}

Future<Uint8List> buildTasksWorkbook({
  required List<Task> tasks,
  required List<TaskExportColumn> columns,
  SpacesApi? spaces,
}) async {
  final lookups = await loadTaskExportLookups(spaces: spaces);
  final table = buildTaskExportTable(
    tasks: tasks,
    columns: columns,
    lookups: lookups,
  );
  return buildXlsxWorkbook(
    sheetName: 'Задачи',
    headers: table.headers,
    rows: table.rows,
  );
}

Future<TaskExportLookups> loadTaskExportLookups({SpacesApi? spaces}) async {
  final users = await loadDirectoryUsers();
  List<Space> spaceRows = const [];
  try {
    spaceRows = await (spaces ?? spacesApi).fetchSpaces();
  } catch (_) {
    spaceRows = const [];
  }
  return TaskExportLookups(
    users: {for (final user in users) user.id: user.label},
    spacesById: {for (final space in spaceRows) space.id: space.name},
    spacesByKey: {for (final space in spaceRows) space.spaceKey: space.name},
  );
}

String _taskRefLabel(TaskRef? ref) {
  if (ref == null) return '';
  final key = ref.key.trim();
  final title = ref.title.trim();
  if (key.isNotEmpty && title.isNotEmpty) return '$key · $title';
  return key.isNotEmpty ? key : title;
}

String _fieldText(TaskFieldValue field, TaskExportLookups lookups) {
  final value = field.value;
  if (value == null) return '';
  switch (field.fieldType) {
    case 'user':
      if (value is List) {
        return value
            .map((item) => lookups.userName(_asUserId(item)))
            .where((name) => name.isNotEmpty)
            .join(', ');
      }
      return lookups.userName(_asUserId(value));
    case 'checkbox':
      if (value == true || value == 1 || value == 'true' || value == '1') {
        return 'Да';
      }
      if (value == false || value == 0 || value == 'false' || value == '0') {
        return 'Нет';
      }
      return '';
    default:
      return field.displayValue;
  }
}

int? _asUserId(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}
