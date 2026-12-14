import 'package:bolt_ui_kit/bolt_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../blocs/tasks/tasks_bloc.dart';
import '../services/attachment_download.dart';
import '../theme/ddt_icons.dart';
import '../theme/ddt_theme.dart';
import '../theme/ddt_typography.dart';
import '../utils/ddt_toast.dart';
import '../utils/task_excel.dart';
import 'ddt_checkbox.dart';
import 'ddt_context_menu.dart';
import 'ddt_dialog.dart';
import 'ddt_filter_dropdown.dart';
import 'ddt_switch.dart';

enum _TaskExportMode { all, requiredOnly, custom }

void showTasksExportPanel({required BuildContext context}) {
  final bloc = context.read<TasksBloc>();
  showDdtDialog<void>(
    context: context,
    width: DdtDialog.wideWidth,
    height: 312,
    builder: (_) => TasksExportPanel(bloc: bloc),
  );
}

class TasksExportPanel extends StatefulWidget {
  const TasksExportPanel({super.key, required this.bloc});

  final TasksBloc bloc;

  @override
  State<TasksExportPanel> createState() => _TasksExportPanelState();
}

class _TasksExportPanelState extends State<TasksExportPanel> {
  final _fieldsAnchorKey = GlobalKey();
  _TaskExportMode _mode = _TaskExportMode.all;
  final Set<String> _excluded = {};
  OverlayEntry? _fieldsEntry;
  var _exporting = false;

  @override
  void dispose() {
    _fieldsEntry?.remove();
    _fieldsEntry = null;
    super.dispose();
  }

  List<TaskExportColumn> _chosen(List<TaskExportColumn> columns) {
    return switch (_mode) {
      _TaskExportMode.all => columns,
      _TaskExportMode.requiredOnly =>
        columns.where((column) => column.required).toList(),
      _TaskExportMode.custom =>
        columns.where((column) => !_excluded.contains(column.id)).toList(),
    };
  }

  void _closeFields() {
    _fieldsEntry?.remove();
    _fieldsEntry = null;
  }

  void _openFields(BuildContext anchorContext, List<TaskExportColumn> columns) {
    if (_fieldsEntry != null || columns.isEmpty) return;
    final anchor = ddtContextMenuAnchorRect(
      context: context,
      anchorContext: anchorContext,
    );
    if (anchor == null) return;
    final overlay = Overlay.of(context, rootOverlay: true);
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (overlayContext) {
        return _ExportFieldOverlay(
          anchor: anchor,
          width: anchor.width,
          columns: columns,
          excluded: _excluded,
          onClose: () {
            if (_fieldsEntry != entry) return;
            _closeFields();
          },
          onChanged: (id, checked) {
            setState(() {
              if (checked) {
                _excluded.remove(id);
              } else {
                _excluded.add(id);
              }
            });
          },
        );
      },
    );
    _fieldsEntry = entry;
    overlay.insert(entry);
  }

  void _toggleFields(BuildContext anchorContext, List<TaskExportColumn> columns) {
    if (_fieldsEntry != null) {
      _closeFields();
      return;
    }
    _openFields(anchorContext, columns);
  }

  void _selectCustom(List<TaskExportColumn> columns) {
    setState(() => _mode = _TaskExportMode.custom);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final anchor = _fieldsAnchorKey.currentContext;
      if (!mounted || anchor == null || _mode != _TaskExportMode.custom) return;
      _openFields(anchor, columns);
    });
  }

  Future<void> _export(List<TaskExportColumn> columns) async {
    if (_exporting) return;
    final chosen = _chosen(columns);
    final tasks = widget.bloc.state.filteredTasks;
    if (tasks.isEmpty) {
      DdtToast.show(message: 'Нет задач для экспорта', type: ToastType.warning);
      return;
    }
    if (chosen.isEmpty) {
      DdtToast.show(
        message: 'Выберите хотя бы одно поле',
        type: ToastType.warning,
      );
      return;
    }

    setState(() => _exporting = true);
    try {
      final bytes = await buildTasksWorkbook(tasks: tasks, columns: chosen);
      await downloadBytes(
        bytes: bytes,
        filename: taskExportFilename(DateTime.now()),
        mimeType:
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      if (!mounted) return;
      _closeFields();
      if (!mounted) return;
      Navigator.of(context).pop();
      DdtToast.show(message: 'Файл с задачами скачан', type: ToastType.success);
    } catch (_) {
      if (!mounted) return;
      DdtToast.show(
        message: 'Не удалось экспортировать задачи',
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<TasksBloc, TasksState>(
      bloc: widget.bloc,
      builder: (context, state) {
        final columns = taskExportColumns(
          queueFields: state.queueFields,
          tasks: state.filteredTasks,
        );
        final chosen = _chosen(columns);
        final canExport =
            !_exporting && state.filteredTasks.isNotEmpty && chosen.isNotEmpty;

        return DdtDialog(
          title: 'Экспорт',
          expandBody: true,
          message: state.filteredTasks.isEmpty
              ? 'Нет задач по текущим фильтрам'
              : 'Будет выгружено задач: ${state.filteredTasks.length}',
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ModeSwitch(
                label: 'Все поля',
                value: _mode == _TaskExportMode.all,
                onChanged: (value) {
                  if (!value) return;
                  _closeFields();
                  setState(() => _mode = _TaskExportMode.all);
                },
              ),
              _ModeSwitch(
                label: 'Только обязательные',
                value: _mode == _TaskExportMode.requiredOnly,
                onChanged: (value) {
                  if (!value) return;
                  _closeFields();
                  setState(() => _mode = _TaskExportMode.requiredOnly);
                },
              ),
              _ModeSwitch(
                label: 'Настроенные',
                value: _mode == _TaskExportMode.custom,
                onChanged: (value) {
                  if (!value) return;
                  _selectCustom(columns);
                },
              ),
              if (_mode == _TaskExportMode.custom) ...[
                SizedBox(height: 8.h),
                DdtFilterDropdownAnchor(
                  key: _fieldsAnchorKey,
                  label: chosen.isEmpty
                      ? 'Ничего не выбрано'
                      : chosen.length == columns.length
                      ? 'Все поля'
                      : 'Выбрано ${chosen.length} из ${columns.length}',
                  active: chosen.isNotEmpty,
                  onTap: () {
                    final anchor = _fieldsAnchorKey.currentContext;
                    if (anchor == null) return;
                    _toggleFields(anchor, columns);
                  },
                ),
              ],
            ],
          ),
          actions: [
            DdtDialogAction(
              label: 'Отмена',
              onPressed: _exporting
                  ? null
                  : () {
                      _closeFields();
                      Navigator.of(context).pop();
                    },
            ),
            DdtDialogAction(
              label: _exporting ? 'Экспорт…' : 'Экспорт',
              icon: DdtIcons.download,
              kind: DdtDialogActionKind.primary,
              onPressed: canExport ? () => _export(columns) : null,
            ),
          ],
        );
      },
    );
  }
}

class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4.h),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: DdtTheme.style(
                fontSize: DdtTypography.labelSize,
                fontWeight: FontWeight.w500,
                color: DdtTheme.taskCardTextPrimary(context),
              ),
            ),
          ),
          SizedBox(width: 8.w),
          DdtSwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _ExportFieldOverlay extends StatefulWidget {
  const _ExportFieldOverlay({
    required this.anchor,
    required this.width,
    required this.columns,
    required this.excluded,
    required this.onChanged,
    required this.onClose,
  });

  final Rect anchor;
  final double width;
  final List<TaskExportColumn> columns;
  final Set<String> excluded;
  final void Function(String id, bool checked) onChanged;
  final VoidCallback onClose;

  @override
  State<_ExportFieldOverlay> createState() => _ExportFieldOverlayState();
}

class _ExportFieldOverlayState extends State<_ExportFieldOverlay> {
  late final Set<String> _excluded = {...widget.excluded};

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final maxLeft = media.size.width - widget.width - 8;
    final left = widget.anchor.left.clamp(8.0, maxLeft);
    final top = widget.anchor.bottom + 4;
    final maxHeight = (media.size.height - top - 8).clamp(120.0, 260.0);

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onClose,
          ),
        ),
        Positioned(
          left: left,
          top: top,
          width: widget.width,
          height: maxHeight,
          child: DdtTheme.contextMenuGlass(
            context: context,
            padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 8.h),
            child: ListView.builder(
              primary: false,
              padding: EdgeInsets.zero,
              itemCount: widget.columns.length,
              itemBuilder: (context, index) {
                final column = widget.columns[index];
                final checked = !_excluded.contains(column.id);
                return DdtCheckbox(
                  value: checked,
                  padding: EdgeInsets.symmetric(vertical: 4.h, horizontal: 4.w),
                  label: column.label,
                  onChanged: (value) {
                    setState(() {
                      if (value) {
                        _excluded.remove(column.id);
                      } else {
                        _excluded.add(column.id);
                      }
                    });
                    widget.onChanged(column.id, value);
                  },
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
