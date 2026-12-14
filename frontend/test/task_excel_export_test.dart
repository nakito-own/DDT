import 'dart:convert';

import 'package:ddt_frontend/models/queue_settings.dart';
import 'package:ddt_frontend/models/task.dart';
import 'package:ddt_frontend/models/task_comment.dart';
import 'package:ddt_frontend/models/task_priority.dart';
import 'package:ddt_frontend/models/task_ref.dart';
import 'package:ddt_frontend/models/task_status.dart';
import 'package:ddt_frontend/models/task_type.dart';
import 'package:ddt_frontend/utils/task_excel.dart';
import 'package:ddt_frontend/utils/xlsx_workbook.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('excel rows use directory labels instead of ids', () {
    final task = Task(
      id: 10,
      key: 'DDT-10',
      title: 'Починить вход',
      status: TaskStatus.inProgress,
      typeId: 8,
      type: TaskType(id: 8, name: 'Баг'),
      description: '**важно**',
      executorId: 7,
      authorId: 3,
      responsibleId: 4,
      ownerId: 5,
      spaceId: 2,
      spaceKey: 'KRR',
      parentId: 42,
      parent: const TaskRef(
        id: 42,
        key: 'DDT-1',
        title: 'Родитель',
        status: TaskStatus.todo,
      ),
      children: const [
        TaskRef(
          id: 43,
          key: 'DDT-2',
          title: 'Дочерняя',
          status: TaskStatus.todo,
        ),
      ],
      timeSet: DateTime(2026, 12, 1, 9, 30),
      priority: TaskPriority.high,
      components: const [TaskComponentRef(id: 9, name: 'API')],
      comments: [TaskComment(id: 1, text: 'Готово', authorId: 3)],
      fieldValues: const [
        TaskFieldValue(
          fieldId: 15,
          name: 'Ревьюер',
          fieldType: 'user',
          value: 11,
        ),
      ],
    );

    final columns = taskExportColumns(
      queueFields: const [
        QueueField(id: 15, name: 'Ревьюер', fieldType: 'user'),
      ],
      tasks: [task],
    );
    final requiredIds = [
      for (final column in columns)
        if (column.required) column.id,
    ];
    expect(requiredIds, [
      'key',
      'title',
      'status',
      'type',
      'author',
      'executor',
      'timeSet',
    ]);
    expect(columns.map((column) => column.label), contains('Ревьюер'));

    final table = buildTaskExportTable(
      tasks: [task],
      columns: columns,
      lookups: const TaskExportLookups(
        users: {7: 'Анна', 3: 'Иван', 4: 'Ольга', 5: 'Пётр', 11: 'Борис'},
        spacesById: {2: 'КРР'},
      ),
    );
    final row = Map<String, String>.fromIterables(
      table.headers,
      table.rows.single,
    );

    expect(row['Ключ'], 'DDT-10');
    expect(row['Статус'], 'В работе');
    expect(row['Тип'], 'Баг');
    expect(row['Приоритет'], 'Высокий');
    expect(row['Исполнитель'], 'Анна');
    expect(row['Автор'], 'Иван');
    expect(row['Ответственный'], 'Ольга');
    expect(row['Владелец'], 'Пётр');
    expect(row['Пространство'], 'КРР');
    expect(row['Компоненты'], 'API');
    expect(row['Родитель'], 'DDT-1 · Родитель');
    expect(row['Дочерние'], 'DDT-2 · Дочерняя');
    expect(row['Комментарии'], 'Иван: Готово');
    expect(row['Ревьюер'], 'Борис');
    expect(row['Описание'], 'важно');

    final joined = row.values.join('\n');
    expect(joined, isNot(contains('42')));
    expect(joined, isNot(contains('#7')));
    expect(joined, isNot(contains('11')));

    final bytes = buildXlsxWorkbook(
      sheetName: 'Задачи',
      headers: table.headers,
      rows: table.rows,
    );
    expect(bytes[0], 0x50);
    expect(bytes[1], 0x4B);
    expect(utf8.decode(bytes, allowMalformed: true), contains('Борис'));
  });
}
