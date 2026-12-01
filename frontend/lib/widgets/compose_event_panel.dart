import 'package:bolt_ui_kit/bolt_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import '../theme/ddt_icons.dart';

import '../blocs/calendar/calendar_bloc.dart';
import '../theme/ddt_theme.dart';
import '../utils/ddt_date_time_picker.dart';
import '../utils/ddt_toast.dart';
import 'ddt_app_input.dart';
import 'ddt_side_panel.dart';
import 'ddt_tappable.dart';
import '../theme/ddt_typography.dart';
import '../widgets/ddt_icon.dart';

Future<bool?> showComposeEventPanel(BuildContext context) {
  return showDdtSidePanel<bool>(context, child: const ComposeEventPanel());
}

class ComposeEventPanel extends StatefulWidget {
  const ComposeEventPanel({super.key});

  @override
  State<ComposeEventPanel> createState() => _ComposeEventPanelState();
}

class _ComposeEventPanelState extends State<ComposeEventPanel> {
  final _formKey = GlobalKey<FormState>();
  final _subjectController = TextEditingController();
  final _locationController = TextEditingController();
  final _bodyController = TextEditingController();

  late DateTime _start;
  late DateTime _end;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _start = DateTime(now.year, now.month, now.day, now.hour + 1);
    _end = _start.add(const Duration(hours: 1));
  }

  @override
  void dispose() {
    _subjectController.dispose();
    _locationController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime(
    BuildContext anchor, {
    required bool isStart,
  }) async {
    final initial = isStart ? _start : _end;
    final value = await showDdtDateTimePicker(
      context: context,
      anchorContext: anchor,
      initialDateTime: initial,
    );
    if (value == null || !mounted) {
      return;
    }

    setState(() {
      if (isStart) {
        _start = value;
        if (!_end.isAfter(_start)) {
          _end = _start.add(const Duration(hours: 1));
        }
      } else {
        _end = value;
      }
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (!_end.isAfter(_start)) {
      DdtToast.show(
        message: 'Время окончания должно быть позже начала',
        type: ToastType.warning,
      );
      return;
    }

    context.read<CalendarBloc>().add(
      CalendarEventCreateRequested(
        subject: _subjectController.text.trim(),
        start: _start,
        end: _end,
        location: _locationController.text.trim(),
        body: _bodyController.text.trim(),
      ),
    );

    if (!mounted) return;
    Navigator.of(context).pop(true);
    DdtToast.show(message: 'Событие создаётся...', type: ToastType.info);
  }

  Widget _dateTile({
    required String label,
    required DateTime value,
    required ValueChanged<BuildContext> onTap,
  }) {
    final format = DateFormat('dd.MM.yyyy HH:mm');

    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: Builder(
        builder: (anchor) => DdtTappable(
          onTap: () => onTap(anchor),
          enableHoverFill: true,
          borderRadius: DdtTheme.inputControlBorderRadius,
          backgroundColor: DdtTheme.inputFillColor(context),
          border: Border.all(color: DdtTheme.borderSubtle(context), width: DdtTheme.borderWidth),
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: DdtTheme.style(
                        fontSize: DdtTypography.labelSmallSize,
                        color: DdtTheme.textSecondary(context),
                      ),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      format.format(value),
                      style: DdtTheme.style(
                        fontSize: DdtTypography.bodySize,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              DdtIcon(
                DdtIcons.calendarDay,
                size: 16.sp,
                color: DdtTheme.textSecondary(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CalendarBloc, CalendarState>(
      buildWhen: (previous, current) =>
          previous.isCreating != current.isCreating,
      builder: (context, state) => DdtSidePanelShell(
        title: 'Новое событие',
        footer: Row(
          children: [
            Expanded(
              child: Button(
                text: 'Отмена',
                type: ButtonType.outlined,
                borderRadius: DdtTheme.radius,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            SizedBox(width: 12.w),
            Expanded(
              child: Button(
                text: state.isCreating ? 'Создание...' : 'Создать',
                borderRadius: DdtTheme.radius,
                onPressed: state.isCreating ? null : _submit,
              ),
            ),
          ],
        ),
        child: Form(
          key: _formKey,
          child: ListView(
            padding: EdgeInsets.all(DdtTheme.spacing.w),
            children: [
              DdtAppInput(
                label: 'Название',
                controller: _subjectController,
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Укажите название события'
                    : null,
              ),
              SizedBox(height: 12.h),
              _dateTile(
                label: 'Начало',
                value: _start,
                onTap: (anchor) => _pickDateTime(anchor, isStart: true),
              ),
              _dateTile(
                label: 'Окончание',
                value: _end,
                onTap: (anchor) => _pickDateTime(anchor, isStart: false),
              ),
              SizedBox(height: 12.h),
              DdtAppInput(label: 'Место', controller: _locationController),
              SizedBox(height: 12.h),
              DdtAppInput(
                label: 'Описание',
                controller: _bodyController,
                type: InputType.multiline,
                minLines: 4,
                maxLines: 10,
              ),
              if (state.errorMessage != null && state.errorMessage!.isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(top: 12.h),
                  child: Text(
                    state.errorMessage!,
                    style: DdtTheme.style(
                      fontSize: DdtTypography.labelSize,
                      color: Colors.redAccent,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
