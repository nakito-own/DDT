import 'package:bolt_ui_kit/bolt_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import 'package:infinite_calendar_view/infinite_calendar_view.dart';

import '../blocs/mail/mail_bloc.dart';
import '../models/calendar_event.dart';
import '../models/calendar_meeting_link.dart';
import '../models/mail_message.dart';
import '../services/ews_api.dart';
import '../theme/ddt_theme.dart';
import '../theme/ddt_typography.dart';
import '../utils/calendar_body_html.dart';
import '../utils/ddt_toast.dart';
import 'calendar_event_card.dart';
import 'calendar_event_tooltip.dart';

const _weekdays = [
  'Понедельник',
  'Вторник',
  'Среда',
  'Четверг',
  'Пятница',
  'Суббота',
  'Воскресенье',
];

/// Invitation card shown instead of the message body.
class MailMeetingInviteView extends StatefulWidget {
  const MailMeetingInviteView({super.key, required this.message});

  final MailMessage message;

  @override
  State<MailMeetingInviteView> createState() => _MailMeetingInviteViewState();
}

class _MailMeetingInviteViewState extends State<MailMeetingInviteView> {
  static const _heightPerMinute = 0.85;
  static const _previewHeight = 360.0;

  final EventsController _events = EventsController();
  List<CalendarEvent> _dayEvents = const [];
  bool _loadingDay = true;
  bool _dayFailed = false;
  CalendarEventResponseAction? _pending;

  MailMeetingInvite get _invite => widget.message.meeting!;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadDay();
    });
  }

  @override
  void didUpdateWidget(MailMeetingInviteView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.message.meeting;
    final next = widget.message.meeting;
    if (oldWidget.message.id != widget.message.id ||
        previous?.start != next?.start ||
        previous?.end != next?.end) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadDay();
      });
      return;
    }
    if (previous?.responseType != next?.responseType ||
        previous?.isCancelled != next?.isCancelled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _publish();
      });
    }
  }

  @override
  void dispose() {
    _events.dispose();
    super.dispose();
  }

  Future<void> _loadDay() async {
    final messageId = widget.message.id;
    final requestedStart = _invite.start;
    if (requestedStart == null) {
      if (!mounted) return;
      setState(() {
        _dayEvents = const [];
        _loadingDay = false;
        _dayFailed = false;
      });
      _publish();
      return;
    }
    if (mounted) {
      setState(() {
        _loadingDay = true;
        _dayFailed = false;
        _dayEvents = const [];
      });
      _publish();
    }
    final day = DateTime(
      requestedStart.toLocal().year,
      requestedStart.toLocal().month,
      requestedStart.toLocal().day,
    );
    try {
      final events = await ewsApi.fetchCalendarEvents(
        start: day,
        end: day.add(const Duration(days: 1)),
      );
      if (!mounted ||
          widget.message.id != messageId ||
          widget.message.meeting?.start != requestedStart) {
        return;
      }
      setState(() {
        _dayEvents = events;
        _loadingDay = false;
      });
    } catch (_) {
      if (!mounted || widget.message.id != messageId) return;
      setState(() {
        _dayEvents = const [];
        _loadingDay = false;
        _dayFailed = true;
      });
    }
    _publish();
  }

  void _publish() {
    final built = <Event>[
      for (final event in _dayWithInvite()) ?_toPlanner(event),
    ];
    _events.updateCalendarData((data) {
      data.clearAll();
      if (built.isNotEmpty) data.addEvents(built);
    });
  }

  List<CalendarEvent> _dayWithInvite() {
    final invite = _invite;
    final previewId = invite.calendarItemId?.isNotEmpty == true
        ? invite.calendarItemId!
        : 'invite:${widget.message.id}';
    final preview = invite.toCalendarEvent(
      id: previewId,
      body: widget.message.body,
      bodyType: widget.message.bodyType,
    );
    var replaced = false;
    final merged = <CalendarEvent>[];
    for (final event in _dayEvents) {
      if (_sameInvite(event, invite, previewId)) {
        if (replaced) continue;
        replaced = true;
        merged.add(preview.copyWith(id: event.id));
        continue;
      }
      merged.add(event);
    }
    if (!replaced && preview.start != null) merged.add(preview);
    return merged;
  }

  bool _sameInvite(
    CalendarEvent event,
    MailMeetingInvite invite,
    String previewId,
  ) {
    if (event.id == previewId) return true;
    final calendarId = invite.calendarItemId;
    if (calendarId != null && calendarId.isNotEmpty && event.id == calendarId) {
      return true;
    }
    final start = event.start?.toLocal();
    final inviteStart = invite.start?.toLocal();
    if (start == null || inviteStart == null) return false;
    return start.year == inviteStart.year &&
        start.month == inviteStart.month &&
        start.day == inviteStart.day &&
        start.hour == inviteStart.hour &&
        start.minute == inviteStart.minute &&
        event.subject.trim() == invite.subject.trim();
  }

  Event? _toPlanner(CalendarEvent event) {
    final start = event.start?.toLocal();
    if (start == null) return null;
    final end = event.end?.toLocal() ?? start.add(const Duration(hours: 1));
    if (!end.isAfter(start)) return null;
    return Event(
      startTime: start,
      endTime: end,
      title: event.subject,
      description: event.location,
      data: event,
      color: Colors.transparent,
      textColor: Colors.transparent,
    );
  }

  Future<void> _respond(CalendarEventResponseAction action) async {
    if (_pending != null || !_invite.canRespond) return;
    setState(() => _pending = action);
    try {
      final response = await ewsApi.respondToMeetingRequest(
        widget.message.id,
        action,
      );
      if (!mounted) return;
      context.read<MailBloc>().add(
        MailMeetingResponseRecorded(
          messageId: widget.message.id,
          responseType: response,
        ),
      );
      DdtToast.show(
        message: switch (action) {
          CalendarEventResponseAction.accept => 'Приглашение принято',
          CalendarEventResponseAction.decline => 'Приглашение отклонено',
          CalendarEventResponseAction.tentative =>
            'Ответ «Предварительно» отправлен',
        },
        type: ToastType.success,
      );
    } catch (error) {
      if (!mounted) return;
      DdtToast.show(
        message: error.toString().replaceFirst('Exception: ', ''),
        type: ToastType.error,
      );
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final invite = _invite;
    final event = invite.toCalendarEvent(
      id: invite.calendarItemId?.isNotEmpty == true
          ? invite.calendarItemId!
          : widget.message.id,
      body: widget.message.body,
      bodyType: widget.message.bodyType,
    );
    final when = calendarEventWhenLabel(event);
    final link = meetingLinkFor(
      location: invite.location,
      html: widget.message.body,
    );
    final place = locationWithoutLinks(invite.location);
    final organizer = (invite.organizer?.trim().isNotEmpty ?? false)
        ? invite.organizer!.trim()
        : widget.message.sender;
    final description = widget.message.body?.trim() ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (when != null)
                  _InviteField(label: 'Время и дата', value: when),
                if (invite.isRecurring)
                  const _InviteField(label: 'Повтор', value: 'Повторяется'),
                if ((place != null && place.isNotEmpty) || link != null)
                  _InviteField(
                    label: 'Место',
                    child: Row(
                      children: [
                        if (place != null && place.isNotEmpty)
                          Expanded(
                            child: Text(
                              place,
                              style: DdtTheme.style(
                                fontSize: DdtTypography.bodySize,
                                fontWeight: FontWeight.w500,
                                height: 1.35,
                                color: DdtTheme.taskCardTextPrimary(context),
                              ),
                            ),
                          ),
                        if (link != null) ...[
                          if (place != null && place.isNotEmpty)
                            SizedBox(width: 8.w),
                          CalendarMeetingJoinButton(link: link),
                        ],
                      ],
                    ),
                  ),
                if (organizer != null && organizer.isNotEmpty)
                  _InviteField(label: 'Организатор', value: organizer),
                if (description.isNotEmpty)
                  _InviteField(
                    label: 'Описание',
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: 140.h),
                      child: SingleChildScrollView(
                        child: widget.message.bodyType == 'html'
                            ? HtmlWidget(
                                adaptCalendarBodyHtml(
                                  description,
                                  isDark:
                                      Theme.of(context).brightness ==
                                      Brightness.dark,
                                ),
                                textStyle: DdtTheme.style(
                                  fontSize: DdtTypography.bodySize,
                                  height: 1.45,
                                  color: DdtTheme.taskCardTextPrimary(context),
                                ),
                              )
                            : Text(
                                description,
                                style: DdtTheme.style(
                                  fontSize: DdtTypography.bodySize,
                                  height: 1.45,
                                  color: DdtTheme.taskCardTextPrimary(context),
                                ),
                              ),
                      ),
                    ),
                  ),
                SizedBox(height: 4.h),
                Text(
                  'День события',
                  style: DdtTheme.style(
                    fontSize: DdtTypography.labelSize,
                    fontWeight: FontWeight.w600,
                    color: DdtTheme.taskCardTextSecondary(context),
                  ),
                ),
                if (_dayFailed) ...[
                  SizedBox(height: 4.h),
                  Text(
                    'Календарь на этот день не загрузился. Показано только приглашение.',
                    style: DdtTheme.style(
                      fontSize: DdtTypography.labelSmallSize,
                      color: DdtTheme.taskCardTextSecondary(context),
                    ),
                  ),
                ],
                SizedBox(height: 8.h),
                SizedBox(
                  height: _previewHeight,
                  child: _DayPreview(
                    events: _events,
                    day: invite.start?.toLocal(),
                    loading: _loadingDay,
                    heightPerMinute: _heightPerMinute,
                    showAllDayBar: _dayWithInvite().any(_spansMultipleDays),
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: 12.h),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: invite.canRespond
                  ? CalendarResponseActions(
                      isLoading: _pending != null,
                      pending: _pending,
                      onRespond: _respond,
                      labeled: true,
                    )
                  : const SizedBox.shrink(),
            ),
            SizedBox(width: 8.w),
            CalendarResponseStatusBadge(
              event: event,
              label: invite.isCancelled ? 'Отменено' : null,
            ),
          ],
        ),
      ],
    );
  }
}

class _DayPreview extends StatelessWidget {
  const _DayPreview({
    required this.events,
    required this.day,
    required this.loading,
    required this.heightPerMinute,
    required this.showAllDayBar,
  });

  final EventsController events;
  final DateTime? day;
  final bool loading;
  final double heightPerMinute;
  final bool showAllDayBar;

  @override
  Widget build(BuildContext context) {
    final border = DdtTheme.borderSubtle(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: DdtTheme.radius,
        border: Border.all(color: border, width: DdtTheme.borderWidth),
      ),
      child: ClipRRect(
        borderRadius: DdtTheme.radius,
        child: day == null
            ? Center(
                child: Text(
                  'В приглашении нет времени события',
                  style: DdtTheme.style(
                    fontSize: DdtTypography.bodySize,
                    color: DdtTheme.taskCardTextSecondary(context),
                  ),
                ),
              )
            : Stack(
                children: [
                  Column(
                    children: [
                      _DayHeading(day: day!),
                      Expanded(
                        child: EventsPlanner(
                          controller: events,
                          initialDate: DateTime(
                            day!.year,
                            day!.month,
                            day!.day,
                          ),
                          daysShowed: 1,
                          heightPerMinute: heightPerMinute,
                          initialVerticalScrollOffset:
                              (heightPerMinute *
                                          (day!.hour * 60 + day!.minute) -
                                      36)
                                  .clamp(0, double.infinity),
                          maxPreviousDays: 0,
                          maxNextDays: 1,
                          horizontalScrollPhysics:
                              const NeverScrollableScrollPhysics(),
                          automaticAdjustHorizontalScrollToDay: false,
                          pinchToZoomParam: const PinchToZoomParameters(
                            pinchToZoom: false,
                          ),
                          daysHeaderParam: const DaysHeaderParam(
                            daysHeaderVisibility: false,
                            daysHeaderHeight: 0,
                          ),
                          fullDayParam: FullDayParam(
                            fullDayEventsBarVisibility: showAllDayBar,
                            showMultiDayEvents: showAllDayBar,
                            fullDayEventsBarDecoration: const BoxDecoration(),
                            fullDayBackgroundColor: Colors.transparent,
                            fullDayEventsBarHeight: showAllDayBar ? 28 : 0,
                            fullDayEventHeight: 24,
                          ),
                          dayParam: DayParam(
                            todayColor: DdtTheme.primaryColor.withValues(
                              alpha:
                                  Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? 0.07
                                  : 0.04,
                            ),
                            dayTopPadding: 0,
                            dayBottomPadding: 8,
                            dayCustomPainter: (heightPerMinute, isToday) =>
                                LinesPainter(
                                  heightPerMinute: heightPerMinute,
                                  isToday: isToday,
                                  lineColor: border,
                                  hourStrokeWidth: 0.75,
                                  halfStrokeWidth: 0.35,
                                  quarterStrokeWidth: 0.15,
                                ),
                            dayEventBuilder: (event, height, width, _) {
                              final calendarEvent = event.data;
                              if (calendarEvent is! CalendarEvent) {
                                return SizedBox(height: height, width: width);
                              }
                              return SizedBox(
                                height: height,
                                width: width,
                                child: CalendarEventCard(
                                  event: calendarEvent,
                                  maxHeight: height,
                                  maxWidth: width,
                                ),
                              );
                            },
                          ),
                          timesIndicatorsParam: TimesIndicatorsParam(
                            timesIndicatorsWidth: 44,
                            timesIndicatorsCustomPainter: (heightPerMinute) =>
                                HoursPainter(
                                  heightPerMinute: heightPerMinute,
                                  showCurrentHour: false,
                                  hourColor: DdtTheme.textSecondary(context),
                                  halfHourColor: DdtTheme.textMuted(
                                    context,
                                  ).withValues(alpha: 0.6),
                                  quarterHourColor: DdtTheme.textMuted(
                                    context,
                                  ).withValues(alpha: 0.3),
                                  currentHourIndicatorColor:
                                      DdtTheme.dangerColor,
                                ),
                          ),
                          currentHourIndicatorParam:
                              const CurrentHourIndicatorParam(
                                currentHourIndicatorColor: DdtTheme.dangerColor,
                              ),
                        ),
                      ),
                    ],
                  ),
                  if (loading)
                    const Positioned(
                      top: 48,
                      right: 8,
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class _DayHeading extends StatelessWidget {
  const _DayHeading({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final isToday =
        DateTime.now().year == day.year &&
        DateTime.now().month == day.month &&
        DateTime.now().day == day.day;
    final accent = Theme.of(context).brightness == Brightness.dark
        ? DdtTheme.accentColor
        : DdtTheme.primaryColor;
    final foreground = DdtTheme.taskCardTextPrimary(context);
    return SizedBox(
      height: 40,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              _weekdays[day.weekday - 1],
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: DdtTheme.style(
                fontSize: DdtTypography.labelSize,
                fontWeight: FontWeight.w600,
                color: isToday
                    ? accent
                    : DdtTheme.taskCardTextSecondary(context),
              ),
            ),
          ),
          SizedBox(width: 8.w),
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isToday ? DdtTheme.primaryColor : Colors.transparent,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Text(
              '${day.day}',
              style: DdtTheme.style(
                fontSize: DdtTypography.labelSize,
                fontWeight: FontWeight.w700,
                color: isToday ? Colors.white : foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InviteField extends StatelessWidget {
  const _InviteField({required this.label, this.value, this.child});

  final String label;
  final String? value;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: 14.h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Text(
              label,
              style: DdtTheme.style(
                fontSize: DdtTypography.bodySize,
                height: 1.35,
                color: DdtTheme.taskCardTextSecondary(context),
              ),
            ),
          ),
          SizedBox(width: 16.w),
          Expanded(
            flex: 8,
            child:
                child ??
                Text(
                  value ?? '',
                  style: DdtTheme.style(
                    fontSize: DdtTypography.bodySize,
                    fontWeight: FontWeight.w500,
                    height: 1.35,
                    color: DdtTheme.taskCardTextPrimary(context),
                  ),
                ),
          ),
        ],
      ),
    );
  }
}

bool _spansMultipleDays(CalendarEvent event) {
  final start = event.start?.toLocal();
  final end = event.end?.toLocal();
  if (start == null || end == null) return false;
  final startDay = DateTime(start.year, start.month, start.day);
  final endDay = DateTime(end.year, end.month, end.day);
  return endDay.isAfter(startDay);
}
